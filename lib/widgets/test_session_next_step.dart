import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/entity_names.dart';
import '../l10n/l10n.dart';
import '../models/feedback/test_session.dart';
import '../repositories/app_repository.dart';
import '../services/test_session/suggestion_result.dart';
import '../utils/test_session_actions.dart';

/// The one step a running session waits for: feedback on its latest run, then
/// the next run, and ending once nothing is left to do. Saving an empty
/// feedback skips the questions.
class TestSessionNextStep extends StatelessWidget {
  final TestSession session;

  const TestSessionNextStep({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    if (!session.isRunning) return const SizedBox.shrink();
    final appRepository = context.watch<AppRepository>();
    final latest = appRepository.setupsInSession(session.id).lastOrNull;
    // Without runs (all removed) the next run starts the session over.
    final rated = latest == null || appRepository.feedbacksForSetup(latest.id).isNotEmpty;
    final (:primary, :secondary) = TestSessionActions.stepsFor(appRepository, session, context.l10n);
    final best = switch (appRepository.suggestionFor(session.id)) {
      Converged(:final bestSetupId) =>
        appRepository.setups[bestSetupId]?.label(context.l10n) ?? context.l10n.testSessionBestRunName,
      _ => null,
    };
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Icon(
              best != null ? Icons.emoji_events_outlined : (rated ? Icons.check_circle_outline : Icons.directions_bike),
              size: 18,
              color: theme.colorScheme.primary,
            ),
            Expanded(
              child: Text(
                switch (latest) {
                  null => context.l10n.testSessionStepNoRuns,
                  _ when rated && best != null => context.l10n.testSessionStepConverged(best),
                  _ when rated && primary.ends => context.l10n.testSessionStepSettled(latest.label(context.l10n)),
                  _ when rated => context.l10n.testSessionStepRated(latest.label(context.l10n)),
                  _ => context.l10n.testSessionStepRide(latest.label(context.l10n)),
                },
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => unawaited(primary.run(context)),
              icon: Icon(primary.icon),
              label: Text(rated ? primary.label : context.l10n.feedbackAddButton),
            ),
            if (secondary != null)
              TextButton(
                onPressed: () => unawaited(secondary.run(context)),
                child: Text(secondary.label),
              ),
          ],
        ),
      ],
    );
  }
}
