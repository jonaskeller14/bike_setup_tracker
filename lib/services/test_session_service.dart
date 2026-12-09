import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData;
import 'package:intl/intl.dart';

import '../l10n/entity_names.dart';
import '../l10n/l10n.dart';
import '../models/adjustment/adjustment.dart';
import '../models/component/component.dart';
import '../models/feedback/ride_feedback.dart';
import '../models/feedback/test_session.dart';
import '../models/feedback/test_session_lock_event.dart';
import '../models/feedback/test_session_method.dart';
import '../models/person.dart';
import '../models/setup.dart';
import '../models/timeline_entry.dart';
import 'bike_adjustment_column_service.dart';
import 'setup_carry_over.dart';
import 'test_session/strategy_knob.dart';
import 'test_session/test_session_strategy.dart';

/// An adjustment a test session can tune, with the component or rider it
/// belongs to.
@immutable
class TestSessionKnob {
  final Adjustment adjustment;
  final String ownerId;
  final String ownerName;
  final IconData ownerIcon;
  final bool isRider;

  const TestSessionKnob({
    required this.adjustment,
    required this.ownerId,
    required this.ownerName,
    required this.ownerIcon,
    required this.isRider,
  });
}

/// Why a session with a method can't start on a bike yet, or [ready].
enum TestSessionReadiness { ready, noTunableAdjustment, noSetup, tooFewSetups }

/// Pure rules of test sessions: which adjustments are knobs, what a run copies
/// from the run before it, and what the method picker tells the rider.
class TestSessionService {
  static const int minCompareSetups = 2;

  /// Every pair of candidates is compared at least once, so more setups mean
  /// many more runs.
  static const int recommendedMaxCompareSetups = 4;

  /// More adjustments at once make it hard to tell which one helped.
  static const int recommendedMaxAdjustments = 5;

  /// A text has no direction to move in, so it can't be tuned.
  static bool isTunable(Adjustment adjustment) =>
      adjustment is! TextAdjustment && adjustment is! DurationAdjustment;

  /// Whether a session with [method] can test [adjustment]: Fine-tune and
  /// Explore only take the knobs their strategy can move (see
  /// [StrategyKnob.of]), a free session any tunable one.
  static bool canTest(Adjustment adjustment, TestSessionMethod? method) => switch (method) {
    PatternSearch() || OrthogonalArray() => StrategyKnob.of(adjustment) != null,
    _ => isTunable(adjustment),
  };

  /// Whether a session with [method] can start on a bike whose [knobs] are
  /// these, whose run 1 would copy [currentSetup], and whose [setups] outside
  /// any session are the candidates to compare. The rider's attributes can't
  /// be tuned between runs, so they don't count.
  static TestSessionReadiness readiness(
    TestSessionMethod? method, {
    required Iterable<TestSessionKnob> knobs,
    required Setup? currentSetup,
    required Iterable<Setup> setups,
  }) {
    if (method is Tournament) {
      final all = setups.toList();
      final differing = all.length >= minCompareSetups &&
          all.any((setup) => TestSessionHistory.differingIds(setup, all.first).isNotEmpty);
      return differing ? TestSessionReadiness.ready : TestSessionReadiness.tooFewSetups;
    }
    if (!knobs.any((knob) => !knob.isRider && canTest(knob.adjustment, method))) {
      return TestSessionReadiness.noTunableAdjustment;
    }
    return currentSetup == null ? TestSessionReadiness.noSetup : TestSessionReadiness.ready;
  }

  /// The tunable adjustments of the bike's components and its rider.
  static List<TestSessionKnob> knobsFor({required Iterable<Component> bikeComponents, Person? rider}) {
    return [
      for (final component in bikeComponents)
        for (final adjustment in component.adjustments.where(isTunable))
          TestSessionKnob(
            adjustment: adjustment,
            ownerId: component.id,
            ownerName: component.name,
            ownerIcon: component.componentType.getIconData(),
            isRider: false,
          ),
      if (rider != null)
        for (final adjustment in rider.adjustments.where(isTunable))
          TestSessionKnob(
            adjustment: adjustment,
            ownerId: rider.id,
            ownerName: rider.name,
            ownerIcon: Person.iconData,
            isRider: true,
          ),
    ];
  }

  /// What [setups] differ in. Component adjustments are compared by column of
  /// the bike details table, so a replaced component's adjustment and its
  /// successor count once. `adjustmentIds` holds every adjustment of the
  /// differing columns, `count` the differing columns and rider attributes.
  static ({List<String> adjustmentIds, int count}) differencesBetween(
    Iterable<Setup> setups,
    BikeAdjustmentProjection projection,
  ) {
    final all = setups.toList();
    if (all.isEmpty) return (adjustmentIds: const [], count: 0);
    bool differ(AdjustmentValue? Function(Setup setup) valueIn) =>
        all.any((setup) => valueIn(setup) != valueIn(all.first));

    final ids = <String>[];
    var count = 0;
    for (final column in projection.columns) {
      if (!differ((setup) => projection.valueFor(setup, column))) continue;
      count++;
      for (final member in projection.laneOf(column)?.members ?? const <SlotLaneMember>[]) {
        ids.addAll([
          for (final adjustment in member.component.adjustments)
            if (laneAdjustmentKey(adjustment) == column.adjustment) adjustment.id,
        ]);
      }
    }
    final personIds = {for (final setup in all) ...setup.personAdjustmentValues.keys}.toList()..sort();
    for (final id in personIds) {
      if (!differ((setup) => setup.personAdjustmentValues[id])) continue;
      count++;
      ids.add(id);
    }
    return (adjustmentIds: ids, count: count);
  }

  /// The columns of [projection] that hold any of [adjustmentIds].
  static List<BikeAdjustmentColumnKey> columnsOf(Iterable<String> adjustmentIds, BikeAdjustmentProjection projection) {
    final ids = adjustmentIds.toSet();
    return [
      for (final column in projection.columns)
        if (projection
                .laneOf(column)
                ?.members
                .any(
                  (member) => member.component.adjustments.any(
                    (adjustment) => ids.contains(adjustment.id) && laneAdjustmentKey(adjustment) == column.adjustment,
                  ),
                ) ??
            false)
          column,
    ];
  }

  /// The knobs a run may change: the session's, minus the locked ones, and
  /// none once the session has ended.
  static Set<String> editableIds(TestSession session) {
    if (!session.isRunning) return const {};
    return session.adjustmentIds.toSet().difference(session.locks.keys.toSet());
  }

  /// The span a run of [session] must stay strictly inside, so it never
  /// changes places with another of its [runs] or a lock event: the run
  /// [runId] between its neighbours, a new run ([runId] null) after them all.
  /// The session's start and end bound it too.
  static ({DateTime after, DateTime? before}) runWindow(
    TestSession session, {
    required Iterable<Setup> runs,
    String? runId,
  }) {
    final at = runs.where((run) => run.id == runId).firstOrNull?.datetime;
    // The first run may sit right at the start and the last right at the end.
    var after = session.startedAtUTC.subtract(const Duration(microseconds: 1));
    DateTime? before = session.endedAtUTC?.add(const Duration(microseconds: 1));
    final marks = [
      for (final run in runs)
        if (run.id != runId) run.datetime,
      for (final event in session.lockEvents) event.atUTC,
    ];
    for (final mark in marks) {
      if (at == null || mark.isBefore(at)) {
        if (mark.isAfter(after)) after = mark;
      } else if (mark.isAfter(at) && (before == null || mark.isBefore(before))) {
        before = mark;
      }
    }
    return (after: after, before: before);
  }

  /// [session]'s lock events once [adjustmentId] is locked at [value], or
  /// released when it is null, at [now]. Only a decision that holds over a run
  /// is kept: an event for the knob after [lastRunUtc] is replaced, and none
  /// is added when the knob ends up as it was at that run.
  static List<TestSessionLockEvent> lockEventsWith(
    TestSession session, {
    required String adjustmentId,
    required AdjustmentValue? value,
    required DateTime? lastRunUtc,
    required DateTime now,
  }) {
    final since = lastRunUtc ?? session.startedAtUTC;
    final kept = [
      for (final event in session.lockEvents)
        if (event.adjustmentId != adjustmentId || !event.atUTC.isAfter(since)) event,
    ];
    if (TestSessionLockEvent.locksAfter(kept)[adjustmentId] == value) return kept;
    return [...kept, TestSessionLockEvent(adjustmentId: adjustmentId, value: value, atUTC: now.toUtc(), atLocal: now)];
  }

  /// The locks that held while [run] of [session] was ridden.
  static Map<String, AdjustmentValue> locksDuring(TestSession session, Setup run) =>
      TestSessionLockEvent.locksAfter(session.lockEvents.where((event) => event.atUTC.isBefore(run.datetime)));

  /// The locks taken after [edited], the latest run of a running [session],
  /// that hold a value [edited] now corrects: adjustment id → the corrected
  /// value. A lock holds what was ridden, so it may follow the correction.
  static Map<String, AdjustmentValue> locksToCorrect(
    TestSession session, {
    required Iterable<Setup> runs,
    required Setup edited,
  }) {
    if (!session.isRunning || runs.lastOrNull?.id != edited.id) return const {};
    final during = locksDuring(session, edited);
    return {
      for (final MapEntry(key: id, value: lock) in session.locks.entries)
        if (during[id] != lock)
          if (edited.bikeAdjustmentValues[id] ?? edited.personAdjustmentValues[id] case final value? when value != lock)
            id: value,
    };
  }

  /// Whether the rider locked every adjustment of a running [session], so
  /// nothing is left to tune. A Compare session has nothing to lock.
  static bool isSettled(TestSession session) =>
      session.isRunning &&
      session.method is! Tournament &&
      session.adjustmentIds.isNotEmpty &&
      session.adjustmentIds.every(session.locks.containsKey);

  /// Whether an ended [session] may run again: only while it is still the latest
  /// thing on its bike, so no change slips in between its runs. Setups count from
  /// the session's start, as one can be backdated between the runs, and other
  /// sessions on their own, as a newer one may have lost all its runs.
  static bool canResume(
    TestSession session, {
    required Iterable<TestSession> sessions,
    required Iterable<Setup> setups,
  }) {
    if (session.isRunning) return false;
    final blockedBySession = sessions.any(
      (other) =>
          other.id != session.id &&
          other.bike == session.bike &&
          (other.isRunning || other.startedAtUTC.isAfter(session.startedAtUTC)),
    );
    if (blockedBySession) return false;
    return !setups.any(
      (setup) =>
          setup.bike == session.bike &&
          setup.testSessionId != session.id &&
          setup.datetime.isAfter(session.startedAtUTC),
    );
  }

  /// Notes of [source], with "Copy of 'Run 2' (1.10.2026)" below (only Tournament)
  static String? runNotes(
    AppLocalizations l10n, {
    required Setup source,
    required TestSession session,
    required String dateFormat,
  }) {
    final notes = source.testSessionId == session.id ? null : source.notes?.trim();
    final text = notes == null || notes.isEmpty ? null : notes;
    if (session.method is! Tournament) return text;
    final copyLine = l10n.testSessionCopyLine(
      source.label(l10n),
      DateFormat(dateFormat, l10n.localeName).format(source.datetimeLocal),
    );
    return text == null ? copyLine : '$text\n\n$copyLine';
  }

  /// Run 1 or a later run: a copy of [source] stamped [now] with [values] (a
  /// proposal) set, and the session's locked values on top, so a lock holds
  /// even when [source] is an older run. A Compare run ignores locks: a locked
  /// value would turn the candidate into a different setup. A [carryOver]
  /// moves the values of replaced components to their successors first.
  static Setup run(
    AppLocalizations l10n, {
    required Setup source,
    required TestSession session,
    required int number,
    Map<String, AdjustmentValue> values = const {},
    SetupCarryOver? carryOver,
    String? notes,
    DateTime? now,
  }) {
    final stamp = now ?? DateTime.now();
    final locks = session.method is Tournament ? const <String, AdjustmentValue>{} : session.locks;
    Map<String, AdjustmentValue> locked(Map<String, AdjustmentValue> current) => {
      ...current,
      for (final MapEntry(:key, :value) in values.entries)
        if (current.containsKey(key)) key: value,
      for (final MapEntry(:key, :value) in locks.entries)
        if (current.containsKey(key)) key: value,
    };
    return Setup(
      name: l10n.testSessionRunName(number),
      notes: notes,
      datetime: stamp.toUtc(),
      datetimeLocal: stamp,
      tags: const {},
      bike: source.bike,
      person: source.person,
      bikeAdjustmentValues: locked(carryOver?.applyTo(source.bikeAdjustmentValues) ?? source.bikeAdjustmentValues),
      personAdjustmentValues: locked(source.personAdjustmentValues),
      testSessionId: session.id,
      sourceSetupId: source.id,
      sourceKind: SetupSourceKind.testSessionRun,
    );
  }

  /// Each run followed by the feedbacks on it, oldest first, or the whole
  /// list newest first to match a descending timeline.
  static List<TimelineEntry> runsAndFeedbacks(
    List<Setup> runs,
    List<RideFeedback> Function(Setup run) feedbacksOf, {
    required bool ascending,
  }) {
    final ordered = [
      for (final run in [...runs]..sort((a, b) => a.datetime.compareTo(b.datetime))) ...[
        SetupEntry(run),
        for (final feedback in feedbacksOf(run).toList()..sort((a, b) => a.dateTimeUTC.compareTo(b.dateTimeUTC)))
          FeedbackTimelineEntry(feedback),
      ],
    ];
    return ascending ? ordered : ordered.reversed.toList();
  }
}
