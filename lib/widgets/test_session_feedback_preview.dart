import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/entity_names.dart';
import '../l10n/l10n.dart';
import '../models/feedback/test_session.dart';
import '../repositories/app_repository.dart';
import '../utils/test_session_actions.dart';
import 'dashed_border_painter.dart';

/// Attached below the card of the latest run of a running session that waits
/// for its feedback: the feedback to come as a ghost item, with the run it
/// will be compared with, so it is clear what the feedback rates.
class TestSessionFeedbackPreview extends StatelessWidget {
  static const _radius = Radius.circular(12);

  /// The run card above squares its bottom corners to join this.
  static const BorderRadius cardBorderRadius = BorderRadius.vertical(top: _radius);

  final TestSession session;

  const TestSessionFeedbackPreview({super.key, required this.session});

  static bool showsFor(AppRepository appRepository, TestSession session) {
    final latest = appRepository.setupsInSession(session.id).lastOrNull;
    return session.isRunning && latest != null && appRepository.feedbacksForSetup(latest.id).isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    if (!showsFor(appRepository, session)) return const SizedBox.shrink();
    final runs = appRepository.setupsInSession(session.id);
    final latest = runs.last;

    // The reference the feedback form picks first: the run the strategy asks
    // for, else the run before.
    final earlier = runs.take(runs.length - 1);
    final asked = appRepository.strategyReferenceFor(latest);
    final reference = earlier.where((run) => run.id == asked).firstOrNull ?? earlier.lastOrNull;
    final theme = Theme.of(context);
    // Muted, outlined and italic: unlike a saved feedback, nothing is rated yet.
    final color = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: CustomPaint(
        painter: DashedBorderPainter(
          color: theme.colorScheme.outlineVariant,
          dashWidth: 6,
          dashSpace: 4,
          borderRadius: _radius.x,
          openTop: true,
        ),
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          titleAlignment: ListTileTitleAlignment.top,
          minLeadingWidth: 0,
          horizontalTitleGap: 8,
          minTileHeight: 0,
          minVerticalPadding: 0,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: _radius)),
          iconColor: color,
          textColor: color,
          leading: const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.rate_review_outlined),
          ),
          title: Text(
            context.l10n.testSessionFeedbackPreviewTitle(latest.label(context.l10n)),
            style: const TextStyle(fontStyle: FontStyle.italic),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: reference == null
              ? null
              : Text(
                  context.l10n.testSessionFeedbackPreviewReference(reference.label(context.l10n)),
                  style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
          // Like the run card's menu and expand buttons, so their icons line up.
          trailing: SizedBox(
            width: kMinInteractiveDimension,
            child: Icon(
              Icons.chevron_right,
              color: PopupMenuTheme.of(context).iconColor ?? IconTheme.of(context).color,
            ),
          ),
          onTap: () => unawaited(TestSessionActions.addRunFeedback(context, session: session)),
        ),
      ),
    );
  }
}
