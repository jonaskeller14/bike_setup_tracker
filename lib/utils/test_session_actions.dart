import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/adjustment_value_text.dart';
import '../l10n/entity_names.dart';
import '../l10n/l10n.dart';
import '../models/adjustment/adjustment.dart';
import '../models/app_settings.dart';
import '../models/bike.dart';
import '../models/feedback/ride_feedback.dart';
import '../models/feedback/test_session.dart';
import '../models/feedback/test_session_method.dart';
import '../models/setup.dart';
import '../pages/forms/setup_page.dart';
import '../pages/forms/test_session_page.dart';
import '../repositories/app_repository.dart';
import '../services/setup_carry_over.dart';
import '../services/test_session/suggestion_result.dart';
import '../services/test_session/test_session_strategy.dart';
import '../services/test_session_service.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/dialogs/confirmation.dart';
import '../widgets/sheets/pick_setup.dart';
import '../widgets/sheets/pick_test_session.dart';
import '../widgets/sheets/test_session_sheet.dart';
import 'carry_over_actions.dart';
import 'component_actions.dart';
import 'feedback_actions.dart';
import 'setup_actions.dart';

typedef SessionStep = ({String label, IconData icon, bool ends, Future<void> Function(BuildContext context) run});

class TestSessionActions {
  /// The bike new setups and sessions land on: the first one in view.
  static String? activeBikeId(AppRepository appRepository) {
    if (appRepository.bikes.isEmpty) return null;
    return appRepository.view.bikes.keys.firstOrNull ?? appRepository.bikes.keys.first;
  }

  /// The sessions running on the bikes in view, or on any bike without one in
  /// view, oldest first.
  static List<TestSession> runningSessionsInView(AppRepository appRepository) {
    if (appRepository.bikes.isEmpty) return const [];
    final inView = appRepository.view.bikes.keys;
    final bikeIds = inView.isEmpty ? appRepository.bikes.keys : inView;
    return [for (final bikeId in bikeIds) ?appRepository.runningSessionFor(bikeId)]
      ..sort((a, b) => a.startedAtUTC.compareTo(b.startedAtUTC));
  }

  /// The bike of the one running session, when more bikes are in view and a
  /// button should say which one it drives; otherwise null.
  static String? runningBikeName(AppRepository appRepository) {
    final sessions = runningSessionsInView(appRepository);
    if (sessions.length != 1 || appRepository.view.bikes.length < 2) return null;
    return appRepository.bikes[sessions.single.bike]?.name;
  }

  /// What a button that adds a setup does instead while a session runs on a
  /// bike in view, so it never opens a different form than its label says:
  /// that session's next step, or with several, a pick of the session first.
  /// Null without a running session.
  static SessionStep? nextStepFor(AppRepository appRepository, AppLocalizations l10n) {
    final sessions = runningSessionsInView(appRepository);
    if (sessions.isEmpty) return null;
    if (sessions.length == 1) return stepsFor(appRepository, sessions.single, l10n).primary;
    return (
      label: l10n.testSessionContinue,
      icon: TestSession.iconData,
      ends: false,
      run: (context) async {
        final session = await showPickTestSessionSheet(context, sessions: sessions);
        if (session == null || !context.mounted) return;
        await stepsFor(context.read<AppRepository>(), session, context.l10n).primary.run(context);
      },
    );
  }

  /// What a running [session] waits for, and the other way to go on: feedback
  /// on its latest run, then the next run, either one with ending as the
  /// alternative. Once the best run is found or every knob is locked, ending,
  /// with [_afterResult] as the alternative.
  static ({SessionStep primary, SessionStep? secondary}) stepsFor(
    AppRepository appRepository,
    TestSession session,
    AppLocalizations l10n,
  ) {
    final SessionStep end = (
      label: l10n.testSessionEndSession,
      icon: Icons.stop,
      ends: true,
      run: (context) => endSession(context, session: session),
    );
    final latest = appRepository.setupsInSession(session.id).lastOrNull;
    if (latest != null && appRepository.feedbacksForSetup(latest.id).isEmpty) {
      return (
        primary: (
          label: l10n.setupOptionAddFeedback,
          icon: RideFeedback.iconData,
          ends: false,
          run: (context) => addRunFeedback(context, session: session),
        ),
        secondary: end,
      );
    }
    if (latest != null && appRepository.isSessionDone(session.id)) {
      return (primary: end, secondary: _afterResult(appRepository, session, l10n));
    }
    return (
      primary: (
        label: l10n.testSessionNextRun,
        icon: Icons.add,
        ends: false,
        run: (context) => addRun(context, session: session),
      ),
      secondary: end,
    );
  }

  /// What a done [session] offers besides ending: its best run when the bike
  /// isn't on it, another Compare setup, or another value from the best run.
  /// With every knob locked, a run could only copy the bike's setup, so none.
  static SessionStep? _afterResult(AppRepository appRepository, TestSession session, AppLocalizations l10n) {
    if (bestToApply(appRepository, session) != null) {
      return (
        label: l10n.testSessionApplyBest,
        icon: Icons.check,
        ends: false,
        run: (context) => applyBestSetup(context, session: session),
      );
    }
    if (TestSessionService.isSettled(session)) return null;
    if (session.method is Tournament) {
      return (
        label: l10n.testSessionRideAnotherSetup,
        icon: Icons.add,
        ends: false,
        run: (context) => addRun(context, session: session),
      );
    }
    return (
      label: l10n.testSessionTryAnotherValue,
      icon: Icons.tune,
      ends: false,
      run: (context) {
        final result = context.read<AppRepository>().suggestionFor(session.id);
        final best = result is Converged ? context.read<AppRepository>().setups[result.bestSetupId] : null;
        return addRun(context, session: session, source: best, askIfUnchanged: true);
      },
    );
  }

  /// Opens the create form, then the form of the first run: a copy of the
  /// bike's current setup (or of the first setup to compare), stamped now. The
  /// session is only recorded once its first run is saved. A bike that runs a
  /// session already gets that session's sheet instead, so nothing is filled
  /// in for nothing.
  static Future<void> startSession(BuildContext context, {Bike? initialBike}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);

    if (appRepository.bikes.isEmpty) {
      messenger.showAppSnackBar(AppSnackBar.error(context, context.l10n.testSessionBikeRequired));
      return;
    }
    final preset = initialBike?.id ?? activeBikeId(appRepository);
    final running = preset == null ? null : appRepository.runningSessionFor(preset);
    final anyFree = appRepository.bikes.keys.any((id) => appRepository.runningSessionFor(id) == null);
    if (running != null && (initialBike != null || !anyFree)) {
      await showTestSessionSheet(context: context, sessionId: running.id);
      return;
    }
    // The form explains a bike that isn't ready, unless no bike is.
    if (!appRepository.bikes.keys.any((id) => isReady(appRepository, id))) {
      final bikeId = preset ?? appRepository.bikes.keys.first;
      final setupMissing = appRepository.testSessionReadiness(bikeId, null) == TestSessionReadiness.noSetup;
      messenger.showAppSnackBar(
        AppSnackBar.error(
          context,
          setupMissing ? context.l10n.testSessionErrRecordSetup : context.l10n.testSessionAdjustmentRequired,
          action: AppSnackBarAction(
            label: context.l10n.snackbarAdd,
            onPressed: () => setupMissing
                ? SetupActions.addSetup(context, initialBike: appRepository.bikes[bikeId])
                : ComponentActions.addComponent(context, initialBike: bikeId),
          ),
        ),
      );
      return;
    }

    final session = await Navigator.push<TestSession>(
      context,
      MaterialPageRoute(
        builder: (context) => TestSessionPage(initialBike: initialBike),
      ),
    );
    if (session == null) return;

    final source = _firstRunSource(appRepository, session);
    if (source == null || !context.mounted) return;
    final carryOver = session.method is Tournament ? await CarryOverActions.confirm(context, setup: source) : null;
    if (!context.mounted) return;
    final firstRun = await Navigator.push<Setup>(
      context,
      MaterialPageRoute(
        builder: (context) => SetupPage.nextRun(
          run: _run(context, source: source, session: session, number: 1, carryOver: carryOver),
          session: session,
        ),
      ),
    );
    if (firstRun == null) return;

    // A first run ridden before the session was created moves its start.
    final started = firstRun.datetime.isBefore(session.startedAtUTC)
        ? session.copyWith(startedAtUTC: firstRun.datetime, startedAtLocal: firstRun.datetimeLocal)
        : session;
    await appRepository.startTestSession(started, firstRun);
  }

  /// Whether a session can start on [bikeId] now with any method.
  static bool isReady(AppRepository appRepository, String bikeId) =>
      appRepository.runningSessionFor(bikeId) == null &&
      const [PatternSearch(), OrthogonalArray(), Tournament(candidateSetupIds: []), null].any(
        (method) => appRepository.testSessionReadiness(bikeId, method) == TestSessionReadiness.ready,
      );

  static Setup _run(
    BuildContext context, {
    required Setup source,
    required TestSession session,
    required int number,
    Map<String, AdjustmentValue> values = const {},
    SetupCarryOver? carryOver,
  }) {
    final dateFormat = context.read<AppSettings>().dateFormat;
    final l10n = context.l10n;
    return TestSessionService.run(
      l10n,
      source: source,
      session: session,
      number: number,
      values: values,
      carryOver: carryOver,
      notes: TestSessionService.runNotes(l10n, source: source, session: session, dateFormat: dateFormat),
    );
  }

  static Setup? _firstRunSource(AppRepository appRepository, TestSession session) {
    final candidates = switch (session.method) {
      Tournament(:final candidateSetupIds) => candidateSetupIds,
      _ => const <String>[],
    };
    if (candidates.isNotEmpty) return appRepository.setups[candidates.first];
    return appRepository.setups[appRepository.resolveSetupId(bikeId: session.bike, atUtc: DateTime.now().toUtc())];
  }

  /// The next run of a running [session]: a copy of [source] (default: the last
  /// run, with the strategy's proposal set) where only the session's knobs can
  /// change. A Compare session copies one of its candidates with every
  /// adjustment locked. With [askIfUnchanged], a run with the values of the
  /// bike's current setup is recorded only on request. Returns the recorded run.
  static Future<Setup?> addRun(
    BuildContext context, {
    required TestSession session,
    Setup? source,
    bool askIfUnchanged = false,
  }) async {
    final appRepository = context.read<AppRepository>();
    if (!session.isRunning) return null;

    final runs = appRepository.setupsInSession(session.id);
    // Every run is rated before the next one, even if only with an empty feedback.
    final latest = runs.lastOrNull;
    if (latest != null && appRepository.feedbacksForSetup(latest.id).isEmpty) {
      final rated = await FeedbackActions.addFeedbackForSetup(context, setup: latest, keepSetup: true);
      if (!rated || !context.mounted) return null;
    }
    final number = runs.length + 1;
    final suggestion = source == null ? appRepository.suggestionFor(session.id) : null;
    final proposal = suggestion is Proposal ? suggestion : null;
    // Without runs (all removed) the next one starts from the bike's current setup, like run 1.
    final from =
        source ??
        (session.method is Tournament
            ? await _pickCandidate(context, session, suggestedId: proposal?.baseSetupId)
            : runs.lastOrNull ??
                  appRepository.setups[appRepository.resolveSetupId(
                    bikeId: session.bike,
                    atUtc: DateTime.now().toUtc(),
                  )]);
    if (from == null || !context.mounted) return null;
    final carryOver = session.method is Tournament ? await CarryOverActions.confirm(context, setup: from) : null;
    if (!context.mounted) return null;

    final run = _run(
      context,
      source: from,
      session: session,
      number: number,
      // A candidate is ridden as it is.
      values: session.method is Tournament ? const {} : proposal?.values ?? const {},
      carryOver: carryOver,
    );

    var saved = await Navigator.push<Setup>(
      context,
      MaterialPageRoute(
        builder: (context) => SetupPage.nextRun(run: run, session: session),
      ),
    );
    final current = appRepository.setups[appRepository.resolveSetupId(
      bikeId: session.bike,
      atUtc: DateTime.now().toUtc(),
    )];
    while (askIfUnchanged &&
        saved != null &&
        current != null &&
        TestSessionHistory.differingIds(current, saved).isEmpty) {
      if (!context.mounted) return null;
      final l10n = context.l10n;
      final record = await showConfirmationDialog(
        context,
        title: l10n.testSessionSameValuesTitle,
        content: l10n.testSessionSameValuesBody(current.label(l10n)),
        falseText: l10n.testSessionChangeValues,
        trueText: l10n.testSessionRecordAnyway,
      );
      if (record) break;
      if (!context.mounted) return null;
      final reopened = saved;
      saved = await Navigator.push<Setup>(
        context,
        MaterialPageRoute(
          builder: (context) => SetupPage.nextRun(run: reopened, session: session),
        ),
      );
    }
    if (saved == null) return null;
    await appRepository.addTestSessionRun(session, saved, proposal: proposal?.values);
    return saved;
  }

  /// The candidates of a Compare session, the [suggestedId] one highlighted.
  static Future<Setup?> _pickCandidate(BuildContext context, TestSession session, {String? suggestedId}) {
    final appRepository = context.read<AppRepository>();
    final candidates = [
      for (final id in (session.method as Tournament).candidateSetupIds) ?appRepository.setups[id],
    ];
    return showPickSetupSheet(
      context,
      title: context.l10n.testSessionPickNextSetup,
      options: candidates,
      suggestedId: suggestedId,
    );
  }

  /// Feedback on the latest run of [session].
  static Future<void> addRunFeedback(BuildContext context, {required TestSession session}) {
    final run = context.read<AppRepository>().setupsInSession(session.id).lastOrNull;
    if (run == null) return Future.value();
    return FeedbackActions.addFeedbackForSetup(context, setup: run, keepSetup: true);
  }

  /// Freezes the knob at its value in the latest run, the one on the bike, or
  /// releases it.
  static Future<void> toggleLock(
    BuildContext context, {
    required TestSession session,
    required String adjustmentId,
  }) async {
    final appRepository = context.read<AppRepository>();
    if (!appRepository.canToggleLockFor(session.id, adjustmentId)) return;
    final messenger = ScaffoldMessenger.of(context);
    unawaited(HapticFeedback.selectionClick());

    if (session.locks.containsKey(adjustmentId)) {
      await appRepository.setTestSessionLock(session, adjustmentId, null);
      return;
    }
    final run = appRepository.setupsInSession(session.id).lastOrNull;
    final AdjustmentValue? value = run?.bikeAdjustmentValues[adjustmentId] ?? run?.personAdjustmentValues[adjustmentId];
    if (value == null) {
      messenger.showAppSnackBar(
        AppSnackBar.error(context, context.l10n.testSessionNoValueToLock(run?.label(context.l10n) ?? '')),
      );
      return;
    }
    await appRepository.setTestSessionLock(session, adjustmentId, value);
  }

  /// After [edited], a saved correction of a session's latest run, offers to
  /// move each lock taken from that run to the corrected value.
  static Future<void> offerLockCorrection(BuildContext context, {required Setup edited}) async {
    final appRepository = context.read<AppRepository>();
    final session = appRepository.testSessions[edited.testSessionId];
    if (session == null) return;
    final corrections = TestSessionService.locksToCorrect(
      session,
      runs: appRepository.setupsInSession(session.id),
      edited: edited,
    );
    for (final MapEntry(key: id, value: corrected) in corrections.entries) {
      final adjustment = appRepository.components.values
          .expand((component) => component.adjustments)
          .where((adjustment) => adjustment.id == id)
          .firstOrNull;
      final l10n = context.l10n;
      String text(AdjustmentValue value) => '${value.displayText(l10n)}${adjustment?.unitSuffix() ?? ''}';
      final locked = text(session.locks[id]!);
      final apply = await showConfirmationDialog(
        context,
        title: l10n.testSessionLockCorrectTitle,
        content: l10n.testSessionLockCorrectBody(
          adjustment?.name ?? l10n.testSessionAdjustmentNotFoundCaps,
          locked,
          text(corrected),
        ),
        falseText: l10n.testSessionLockCorrectKeep(locked),
        trueText: l10n.testSessionLockCorrectApply(text(corrected)),
      );
      if (!context.mounted) return;
      if (!apply) continue;
      if (appRepository.testSessions[session.id] case final current?) {
        await appRepository.setTestSessionLock(current, id, corrected);
      }
      if (!context.mounted) return;
    }
  }

  /// Ends [session]. With a best run the bike isn't on, the snackbar offers
  /// to apply it instead of the undo: the session has its result.
  static Future<void> endSession(BuildContext context, {required TestSession session}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);
    // The snackbar outlives the sheet it may be tapped from.
    final navigator = Navigator.of(context);
    final l10n = context.l10n;
    final best = bestToApply(appRepository, session);

    await appRepository.endTestSession(session);
    unawaited(HapticFeedback.successNotification());

    if (!context.mounted) return;
    messenger.showAppSnackBar(
      AppSnackBar.info(
        context,
        l10n.testSessionEndedSnack(session.label(l10n)),
        duration: const Duration(seconds: 5),
        action: best == null
            ? AppSnackBarAction(label: l10n.undo, onPressed: () async => appRepository.editTestSession(session))
            : AppSnackBarAction(
                label: l10n.testSessionApplyBest,
                onPressed: () async {
                  if (navigator.mounted) await SetupActions.restoreCopy(navigator.context, setup: best);
                },
              ),
      ),
    );
  }

  /// The best run (or Compare candidate) of [session] once its method found
  /// one, unless the bike's current setup has its values already: Compare
  /// often ends on another candidate, and Explore on the baseline.
  static Setup? bestToApply(AppRepository appRepository, TestSession session) {
    final result = appRepository.suggestionFor(session.id);
    final best = result is Converged ? appRepository.setups[result.bestSetupId] : null;
    if (best == null) return null;
    final current = appRepository.setups[appRepository.resolveSetupId(bikeId: best.bike, atUtc: DateTime.now().toUtc())];
    if (current != null && TestSessionHistory.differingIds(current, best).isEmpty) return null;
    return best;
  }

  /// Ends [session] if it still runs, then records a copy of its best run as
  /// a normal setup dated now, so the bike is on it.
  static Future<void> applyBestSetup(BuildContext context, {required TestSession session}) async {
    final appRepository = context.read<AppRepository>();
    final best = bestToApply(appRepository, session);
    if (best == null) return;
    final current = appRepository.testSessions[session.id] ?? session;
    if (current.isRunning) {
      await appRepository.endTestSession(current);
      unawaited(HapticFeedback.successNotification());
    }
    if (!context.mounted) return;
    await SetupActions.restoreCopy(context, setup: best);
  }

  static Future<void> resumeSession(BuildContext context, {required TestSession session}) async {
    final appRepository = context.read<AppRepository>();

    if (!appRepository.canResumeTestSession(session)) {
      ScaffoldMessenger.of(context).showAppSnackBar(AppSnackBar.error(context, context.l10n.testSessionResumeBlocked));
      return;
    }

    unawaited(HapticFeedback.mediumImpact());
    await appRepository.resumeTestSession(session);
  }

  /// Only the name changes: the runs already depend on everything else.
  static Future<void> editSession(BuildContext context, {required TestSession session}) async {
    final appRepository = context.read<AppRepository>();

    final edited = await Navigator.push<TestSession>(
      context,
      MaterialPageRoute(builder: (context) => TestSessionPage.edit(session: session)),
    );
    if (edited == null) return;

    await appRepository.editTestSession(edited);
  }

  /// Moves the session to the trash with its runs and their feedbacks.
  static Future<void> removeSession(BuildContext context, {required TestSession session}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;

    unawaited(HapticFeedback.mediumImpact());
    final removed = await appRepository.removeTestSessions([session]);

    if (!context.mounted) return;
    messenger.showAppSnackBar(
      AppSnackBar.info(
        context,
        l10n.testSessionMovedToTrash(session.label(l10n)),
        duration: const Duration(seconds: 5),
        action: AppSnackBarAction(
          label: l10n.undo,
          onPressed: () async =>
              appRepository.restoreTestSessions([session], runs: removed.runs, feedbacks: removed.feedbacks),
        ),
      ),
    );
  }

  /// Whether a setup may be recorded on [bikeId] now. A running session asks to
  /// end first, so no change slips in between its runs.
  static Future<bool> ensureNoRunningSession(BuildContext context, {required String? bikeId}) async {
    final appRepository = context.read<AppRepository>();
    final session = bikeId == null ? null : appRepository.runningSessionFor(bikeId);
    if (session == null) return true;

    final end = await showConfirmationDialog(
      context,
      title: context.l10n.testSessionEndFirstTitle,
      content: context.l10n.testSessionEndFirstBody(session.label(context.l10n)),
      trueText: context.l10n.testSessionEndSession,
    );
    if (!end) return false;

    await appRepository.endTestSession(session);
    return true;
  }

  static Future<void> restoreTestSession(BuildContext context, {required TestSession session}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    await appRepository.restoreTestSessions([session]);

    if (!context.mounted) return;
    messenger.showAppSnackBar(
      AppSnackBar.info(
        context,
        l10n.testSessionRestoredFromTrash(session.label(l10n)),
        duration: const Duration(seconds: 5),
        action: AppSnackBarAction(
          label: l10n.undo,
          onPressed: () async => appRepository.removeTestSessions([session]),
        ),
      ),
    );
  }
}
