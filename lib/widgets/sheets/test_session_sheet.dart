import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/adjustment_value_text.dart';
import '../../l10n/entity_names.dart';
import '../../l10n/l10n.dart';
import '../../l10n/test_session_text.dart';
import '../../models/adjustment/adjustment.dart';
import '../../models/feedback/test_session.dart';
import '../../models/feedback/test_session_lock_event.dart';
import '../../models/feedback/test_session_method.dart';
import '../../pages/details/setup_details_page.dart';
import '../../repositories/app_repository.dart';
import '../../services/bike_adjustment_column_service.dart';
import '../../services/test_session_service.dart';
import '../../utils/test_session_actions.dart';
import '../display_data/test_session_run_table.dart';
import '../empty_state_placeholder.dart';
import '../initial_changed_value_legend.dart';
import '../items/feedback_list_tile.dart';
import '../items/setup_tile.dart';
import '../items/tile_meta_row.dart';
import '../running_badge.dart';
import '../sticky_section.dart';
import '../test_session_feedback_preview.dart';
import '../test_session_next_step.dart';
import '../test_session_progress.dart';
import '../test_session_suggestion.dart';
import '../text/section_title.dart';
import 'sheet_header.dart';

Future<void> showTestSessionSheet({required BuildContext context, required String sessionId}) {
  return showModalBottomSheet<void>(
    useSafeArea: true,
    isScrollControlled: true,
    context: context,
    builder: (context) => TestSessionSheetContent(sessionId: sessionId),
  );
}

class TestSessionSheetContent extends StatelessWidget {
  final String sessionId;

  const TestSessionSheetContent({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final session = appRepository.testSessions[sessionId];
    if (session == null) {
      return Padding(padding: const EdgeInsets.all(24), child: Text(context.l10n.testSessionGone));
    }
    final theme = Theme.of(context);
    final runs = appRepository.setupsInSession(session.id);
    final lockBase = runs.lastOrNull?.label(context.l10n) ?? '';

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(
            title: session.label(context.l10n),
            leadingIcon: const Icon(TestSession.iconData),
            titleMaxLines: 2,
            onEdit: () => unawaited(TestSessionActions.editSession(context, session: session)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (session.isRunning)
                  const RunningBadge()
                else
                  TileMetaRow(icon: Icons.stop_circle_outlined, text: context.l10n.testSessionEnded),
                TileMetaRow(icon: Icons.psychology, text: testSessionMethodLabel(session.method, context.l10n)),
                TileMetaRow(
                  icon: Icons.repeat,
                  text: context.l10n.testSessionRunsCount(runs.length),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      testSessionMethodDescription(session.method, context.l10n),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                  _section(
                    context,
                    title: context.l10n.componentFormAdjustmentsTitle,
                    children: [
                      if (session.isRunning && session.method is! Tournament)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Text(
                            appRepository.locksAllowedFor(session.id)
                                ? context.l10n.testSessionLockInfo(lockBase)
                                : context.l10n.testSessionLockAfterPattern,
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      _knobs(context, appRepository, session),
                    ],
                  ),
                  if (runs.isNotEmpty)
                    _section(
                      context,
                      title: context.l10n.testSessionRunTableTitle,
                      legend: InitialChangedValueLegend.tooltipSpan(context, showDangling: true),
                      children: [TestSessionRunTable(session: session)],
                    ),
                  _section(
                    context,
                    title: context.l10n.testSessionRunsTitle,
                    children: [..._runs(context, appRepository, session), TestSessionSuggestion(session: session)],
                  ),
                ],
              ),
            ),
          ),
          if (session.isRunning)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (appRepository.progressFor(session.id) case final progress?)
                    TestSessionProgress(progress: progress),
                  TestSessionNextStep(session: session),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _resume(context, appRepository, session),
            ),
        ],
      ),
    );
  }

  /// An ended session runs again from here. Blocked, the button stays and says
  /// why, like the tile's menu.
  Widget _resume(BuildContext context, AppRepository appRepository, TestSession session) {
    final theme = Theme.of(context);
    final canResume = appRepository.canResumeTestSession(session);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: canResume ? () => unawaited(TestSessionActions.resumeSession(context, session: session)) : null,
          icon: const Icon(Icons.play_arrow),
          label: Text(context.l10n.testSessionResume),
        ),
        if (!canResume)
          Text(
            context.l10n.testSessionResumeBlocked,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }

  /// A section whose title stays pinned to the top while its content scrolls.
  Widget _section(
    BuildContext context, {
    required String title,
    InlineSpan? legend,
    required List<Widget> children,
  }) {
    return StickySection(
      header: ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: SectionTitle(title: title, legend: legend),
      ),
      content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  /// One chip per adjustment: free ones can move, locked ones hold their value.
  Widget _knobs(BuildContext context, AppRepository appRepository, TestSession session) {
    final labels = _KnobLabels.of(appRepository, session);
    final knobs = labels.knobs;
    String labelOf(String id) => labels.labelOf(id, context.l10n);

    // The candidates are ridden as they are, so there is nothing to lock.
    if (session.method is Tournament) {
      final theme = Theme.of(context);
      final style = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
      // Like the bike details table, so a replaced component's adjustment keeps its column.
      final projection = BikeAdjustmentColumnService.build(
        bikeId: session.bike,
        setups: appRepository.setups.values,
        components: appRepository.components.values,
        hierarchy: appRepository.componentHierarchy,
        history: appRepository.setupHistory,
      );
      final labels = [
        for (final column in TestSessionService.columnsOf(session.adjustmentIds, projection))
          projection.columnLabel(column, context.l10n),
        for (final id in session.adjustmentIds)
          if (knobs[id]?.isRider ?? false) labelOf(id),
      ];
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.testSessionDiffering, style: style),
            for (final label in labels) Text('•  $label', style: style),
          ],
        ),
      );
    }

    final lockBase = appRepository.setupsInSession(session.id).lastOrNull?.label(context.l10n) ?? '';
    // A locked chip shows the value the lock holds.
    String chipLabelOf(String id) {
      final lock = session.locks[id];
      if (lock == null) return labelOf(id);
      return '${labelOf(id)} · ${labels.valueText(id, lock, context.l10n)}';
    }

    Widget chip(String id) {
      final canToggle = appRepository.canToggleLockFor(session.id, id);
      return FilterChip(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        showCheckmark: false,
        avatar: Icon(session.locks.containsKey(id) ? Icons.lock : Icons.swap_vert, size: 18),
        label: Text(chipLabelOf(id), maxLines: 1, overflow: TextOverflow.ellipsis),
        tooltip: !canToggle
            ? null
            : session.locks.containsKey(id)
            ? context.l10n.testSessionLockedTooltip
            : context.l10n.testSessionLockTooltip(lockBase),
        selected: session.locks.containsKey(id),
        onSelected: canToggle
            ? (_) => unawaited(TestSessionActions.toggleLock(context, session: session, adjustmentId: id))
            : null,
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [for (final id in session.adjustmentIds) chip(id)],
      ),
    );
  }

  /// One card per run, oldest first: the run's values and the feedbacks on it.
  /// Collapsed, a run shows the session's adjustments so the runs compare.
  List<Widget> _runs(BuildContext context, AppRepository appRepository, TestSession session) {
    final runs = appRepository.setupsInSession(session.id);
    if (runs.isEmpty) {
      return [
        EmptyStatePlaceholder(
          icon: Icons.repeat,
          title: context.l10n.testSessionNoRunsTitle,
          // The next step below already offers the action to a running session.
          subtitle: session.isRunning ? context.l10n.testSessionNoRunsSubtitle : null,
        ),
      ];
    }

    final adjustmentIds = session.adjustmentIds.toSet();
    final labels = _KnobLabels.of(appRepository, session);
    // Each lock event sits after the run it was decided on.
    List<TestSessionLockEvent> eventsBetween(DateTime? fromUtc, DateTime? toUtc) => [
      for (final event in session.lockEvents)
        if ((fromUtc == null || !event.atUTC.isBefore(fromUtc)) && (toUtc == null || event.atUTC.isBefore(toUtc)))
          event,
    ];
    final beforeFirst = eventsBetween(null, runs.first.datetime);
    final afterRun = [
      for (final (i, run) in runs.indexed) eventsBetween(run.datetime, runs.elementAtOrNull(i + 1)?.datetime),
    ];
    final showFeedbackPreview = TestSessionFeedbackPreview.showsFor(appRepository, session);
    return [
      if (beforeFirst.isNotEmpty) _lockEvents(context, beforeFirst, labels),
      for (final (i, run) in runs.indexed) ...[
        Card.outlined(
          key: ValueKey(run.id),
          margin: showFeedbackPreview && i == runs.length - 1
              ? const EdgeInsets.fromLTRB(16, 4, 16, 0)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          shape: showFeedbackPreview && i == runs.length - 1
              ? RoundedRectangleBorder(
                  borderRadius: TestSessionFeedbackPreview.cardBorderRadius,
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                )
              : null,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SetupTile(
                setupId: run.id,
                collapsedAdjustmentIds: adjustmentIds,
                onTap: () => unawaited(
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          SetupDetailsPage(setupIds: runs.map((run) => run.id).toList(), initialSetup: run),
                    ),
                  ),
                ),
              ),
              for (final feedback
                  in appRepository.feedbacksForSetup(run.id).toList()
                    ..sort((a, b) => a.dateTimeUTC.compareTo(b.dateTimeUTC))) ...[
                const Divider(height: 1),
                FeedbackListTile(key: ValueKey(feedback.id), feedback: feedback, showBike: false),
              ],
            ],
          ),
        ),
        if (showFeedbackPreview && i == runs.length - 1) TestSessionFeedbackPreview(session: session),
        if (afterRun[i].isNotEmpty) _lockEvents(context, afterRun[i], labels),
      ],
    ];
  }

  /// The locks and releases decided between two runs, in one item.
  Widget _lockEvents(BuildContext context, List<TestSessionLockEvent> events, _KnobLabels labels) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodySmall?.copyWith(color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          for (final event in events)
            Row(
              spacing: 8,
              children: [
                Icon(event.isRelease ? Icons.lock_open : Icons.lock, size: 16, color: color),
                Expanded(
                  child: Text(
                    switch (event.value) {
                      null => context.l10n.testSessionLockEventReleased(
                        labels.labelOf(event.adjustmentId, context.l10n),
                      ),
                      final value => context.l10n.testSessionLockEventLocked(
                        labels.labelOf(event.adjustmentId, context.l10n),
                        labels.valueText(event.adjustmentId, value, context.l10n),
                      ),
                    },
                    style: style,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The names of a session's adjustments, with the owner only where two share
/// a name, e.g. the fork's and the shock's rebound.
class _KnobLabels {
  final Map<String, TestSessionKnob> knobs;
  final List<String> _names;

  _KnobLabels._(this.knobs, this._names);

  factory _KnobLabels.of(AppRepository appRepository, TestSession session) {
    final now = DateTime.now().toUtc();
    final knobs = {
      for (final knob in TestSessionService.knobsFor(
        bikeComponents: appRepository.components.values.where(
          (component) => appRepository.componentHierarchy.bikeAt(component.id, now) == session.bike,
        ),
        rider: appRepository.persons[appRepository.bikes[session.bike]?.person],
      ))
        knob.adjustment.id: knob,
    };
    return _KnobLabels._(knobs, session.adjustmentIds.map((id) => knobs[id]?.adjustment.name).nonNulls.toList());
  }

  String labelOf(String id, AppLocalizations l10n) {
    final knob = knobs[id];
    if (knob == null) return l10n.testSessionAdjustmentNotFoundCaps;
    final name = knob.adjustment.name;
    return _names.where((other) => other == name).length > 1 ? '${knob.ownerName} · $name' : name;
  }

  String valueText(String id, AdjustmentValue value, AppLocalizations l10n) =>
      '${value.displayText(l10n)}${knobs[id]?.adjustment.unitSuffix() ?? ''}';
}
