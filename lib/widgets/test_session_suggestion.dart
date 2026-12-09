import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/entity_names.dart';
import '../l10n/enum_labels.dart';
import '../l10n/l10n.dart';
import '../models/app_settings.dart';
import '../models/feedback/test_session.dart';
import '../models/feedback/test_session_method.dart';
import '../models/setup.dart';
import '../repositories/app_repository.dart';
import '../services/dangling_adjustment_service.dart';
import '../services/test_session/suggestion_result.dart';
import '../services/test_session_service.dart';
import '../utils/test_session_actions.dart';
import 'dashed_border_painter.dart';
import 'lists/adjustment_compact_display/adjustment_compact_display_list.dart';

/// Below the runs of a session: the run the strategy suggests next as a ghost
/// item, the best run once nothing is left to try, or what blocks the
/// strategy, such as locks on every adjustment. Nothing while it waits for
/// feedback. An ended session keeps only its result.
class TestSessionSuggestion extends StatelessWidget {
  final TestSession session;

  const TestSessionSuggestion({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final theme = Theme.of(context);
    final runs = appRepository.setupsInSession(session.id);
    // A free session has no strategy to say so.
    if (session.isRunning && TestSessionService.isSettled(session)) {
      return _notice(
        context,
        icon: Icons.lock_outline,
        color: theme.colorScheme.primary,
        text: context.l10n.suggestionAllLocked,
      );
    }

    return switch (appRepository.suggestionFor(session.id)) {
      final Proposal proposal when session.isRunning && runs.isNotEmpty => _ghostRun(context, appRepository, proposal),
      Converged(:final bestSetupId, :final drift) => _converged(
        context,
        // A Compare session names a candidate; the run that rode it is shown beside it.
        best: appRepository.setups[bestSetupId],
        run: session.method is Tournament
            ? runs.reversed.where((run) => run.sourceSetupId == bestSetupId).firstOrNull
            : null,
        summary: switch (session.method) {
          PatternSearch() => context.l10n.testSessionConvergedFineTune,
          OrthogonalArray() => context.l10n.testSessionConvergedExplore,
          _ => context.l10n.testSessionConvergedCompare,
        },
        drift: drift,
        // While the session runs, the next step offers it.
        canApply: !session.isRunning && TestSessionActions.bestToApply(appRepository, session) != null,
      ),
      NoSuggestion(:final reason) when session.isRunning && reason.kind == SuggestionNoteKind.noneMovable => _notice(
        context,
        icon: Icons.info_outline,
        color: theme.colorScheme.onSurfaceVariant,
        text: reason.text(context.l10n),
      ),
      InvalidData(:final error) when session.isRunning => _notice(
        context,
        icon: Icons.error_outline,
        color: theme.colorScheme.error,
        text: error.text(context.l10n),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _ghostRun(BuildContext context, AppRepository appRepository, Proposal proposal) {
    final theme = Theme.of(context);
    final runs = appRepository.setupsInSession(session.id);
    final last = runs.last;
    final next = TestSessionService.run(
      context.l10n,
      source: last,
      session: session,
      number: runs.length + 1,
      values: proposal.values,
    );
    final breakdown = DanglingAdjustmentService.analyzeSetup(
      setup: next,
      components: appRepository.components.values,
      persons: appRepository.persons.values,
    );
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: CustomPaint(
        painter: DashedBorderPainter(
          color: theme.colorScheme.outlineVariant,
          strokeWidth: 1.5,
          dashWidth: 6,
          dashSpace: 4,
          borderRadius: 12,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => unawaited(TestSessionActions.addRun(context, session: session)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12, end: 16),
                  child: Row(
                    spacing: 8,
                    children: [
                      Icon(Icons.tips_and_updates_outlined, size: 18, color: theme.colorScheme.onSurfaceVariant),
                      Expanded(
                        child: Text(
                          context.l10n.testSessionSuggestedName(next.label(context.l10n)),
                          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      // Like a run card's menu and expand buttons, so their icons line up.
                      SizedBox(
                        width: kMinInteractiveDimension,
                        child: Icon(
                          Icons.chevron_right,
                          color: PopupMenuTheme.of(context).iconColor ?? IconTheme.of(context).color,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(proposal.rationale.text(context.l10n), style: mutedStyle),
                ),
                AdjustmentCompactDisplayList(
                  components: breakdown.components,
                  persons: [?breakdown.person],
                  adjustmentValues: {...next.bikeAdjustmentValues, ...next.personAdjustmentValues},
                  previousAdjustmentValues: {...last.bikeAdjustmentValues, ...last.personAdjustmentValues},
                  showRowIcons: true,
                  displayOnlyChanges: true,
                  displayPersonAdjustmentValues: context.read<AppSettings>().enablePerson,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The winner as a card: fades in while the trophy pops, once.
  Widget _converged(
    BuildContext context, {
    required Setup? best,
    required Setup? run,
    required String summary,
    required bool drift,
    required bool canApply,
  }) {
    final theme = Theme.of(context);
    final name = best?.label(context.l10n) ?? context.l10n.testSessionBestRunName;
    final label = session.method is Tournament ? context.l10n.testSessionBestSetup : context.l10n.testSessionBestRun;
    final onContainer = theme.colorScheme.onPrimaryContainer;
    final animate = !MediaQuery.disableAnimationsOf(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: animate ? const Duration(milliseconds: 500) : Duration.zero,
        curve: Curves.easeOut,
        builder: (context, opacity, child) => Opacity(opacity: opacity, child: child),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                spacing: 16,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: animate ? const Duration(milliseconds: 900) : Duration.zero,
                    curve: Curves.elasticOut,
                    builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                    child: Icon(Icons.emoji_events, size: 40, color: onContainer),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(color: onContainer, letterSpacing: 1.2),
                        ),
                        Text(
                          name,
                          style: theme.textTheme.titleLarge?.copyWith(color: onContainer, fontWeight: FontWeight.bold),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (run != null)
                          Text(
                            '(${run.label(context.l10n)})',
                            style: theme.textTheme.bodyMedium?.copyWith(color: onContainer),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        Text(summary, style: theme.textTheme.bodyMedium?.copyWith(color: onContainer)),
                      ],
                    ),
                  ),
                ],
              ),
              if (drift)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Icon(Icons.warning_amber_outlined, size: 18, color: onContainer),
                    Expanded(
                      child: Text(
                        context.l10n.testSessionDrift,
                        style: theme.textTheme.bodySmall?.copyWith(color: onContainer),
                      ),
                    ),
                  ],
                ),
              // The bike stays on the session's last run, which isn't always the best.
              if (canApply)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: () => unawaited(TestSessionActions.applyBestSetup(context, session: session)),
                    icon: const Icon(Icons.check),
                    label: Text(context.l10n.testSessionApplyBest),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _notice(BuildContext context, {required IconData icon, required Color color, required String text}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Icon(icon, size: 18, color: color),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
