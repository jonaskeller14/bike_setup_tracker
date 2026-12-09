import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../icons/simple_icons.dart';
import '../../l10n/entity_names.dart';
import '../../l10n/enum_labels.dart';
import '../../l10n/feedback_text.dart';
import '../../l10n/l10n.dart';
import '../../models/app_settings.dart';
import '../../models/bike.dart';
import '../../models/feedback/feedback_summary.dart';
import '../../models/feedback/ride_feedback.dart';
import '../../models/setup.dart';
import '../../repositories/app_repository.dart';
import '../../theme.dart';
import '../../utils/feedback_actions.dart';
import '../../utils/map_actions.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/items/context_location_weather_card.dart';
import '../../widgets/items/context_meta_card.dart';
import '../../widgets/map_pins.dart';
import '../../widgets/sheets/setup_details.dart';
import '../../widgets/sheets/sheet.dart';
import '../../widgets/sheets/strava_activity.dart';

/// Every answer of one feedback, with its setup and context. Shown in
/// `showFeedbackDetailsSheet`; nothing opens it as a page of its own.
class FeedbackDetailsContent extends StatelessWidget {
  final String feedbackId;
  final bool showEditButton;
  final bool showCloseButton;
  final bool showViewOnMap;

  const FeedbackDetailsContent({
    super.key,
    required this.feedbackId,
    this.showEditButton = false,
    this.showCloseButton = false,
    this.showViewOnMap = true,
  });

  @override
  Widget build(BuildContext context) {
    final appSettings = context.watch<AppSettings>();
    final appRepository = context.watch<AppRepository>();
    final feedback = appRepository.feedbacks[feedbackId];

    if (feedback == null) {
      return EmptyStatePlaceholder.error(
        title: context.l10n.feedbackDetailsNotFoundTitle,
        subtitle: context.l10n.feedbackDetailsNotFoundSubtitle,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, feedback: feedback, appSettings: appSettings, setups: appRepository.setups),
        const Divider(height: 1),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _setupCard(context, feedback: feedback),
                ..._comparisonCards(context, feedback: feedback),
                ContextMetaCard(notes: feedback.notes, tags: const {}, attachments: const []),
                ContextLocationWeatherCard(
                  position: feedback.position,
                  place: feedback.place,
                  displayName: context.l10n.feedbackName,
                  mapPin: const FeedbackMapPin(),
                  weather: feedback.weather,
                  onViewOnMap: showViewOnMap ? () => MapActions.openFeedbackOnMap(context, feedback) : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _header(
    BuildContext context, {
    required RideFeedback feedback,
    required AppSettings appSettings,
    required Map<String, Setup> setups,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  feedback.verdict(setups, context.l10n) ?? context.l10n.feedbackName,
                  style: Theme.of(context).textTheme.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  "${DateFormat(appSettings.dateFormat, context.l10n.localeName).format(feedback.dateTimeLocal)} • ${DateFormat(appSettings.timeFormat, context.l10n.localeName).format(feedback.dateTimeLocal)}",
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
          if (showEditButton) ...[
            const SizedBox(width: 12),
            sheetEditButton(context, onPressed: () => FeedbackActions.editFeedback(context, feedback: feedback)),
          ],
          if (showCloseButton) ...[
            const SizedBox(width: 8),
            sheetCloseButton(context),
          ],
        ],
      ),
    );
  }

  /// In the sheet, the setup replaces it rather than stacking a second sheet.
  Future<void> _openSetup(BuildContext context, Setup setup) async {
    if (!showCloseButton) {
      await showSetupDetailsSheet(context: context, setupId: setup.id, showViewOnMap: showViewOnMap);
      return;
    }
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);

    navigator.pop();
    await route?.popped;
    if (!navigator.mounted) return;

    await showSetupDetailsSheet(context: navigator.context, setupId: setup.id, showViewOnMap: showViewOnMap);
  }

  Widget _setupCard(BuildContext context, {required RideFeedback feedback}) {
    final appRepository = context.watch<AppRepository>();
    final colorScheme = Theme.of(context).colorScheme;

    final bike = appRepository.bikes[feedback.bike];
    final resolved = appRepository.resolvedSetupFor(feedback);
    final storedName = appRepository.setups[feedback.setupId]?.label(context.l10n) ?? context.l10n.feedbackDeletedSetup;
    final activityId = feedback.stravaActivityId;
    final activity = activityId == null ? null : appRepository.stravaActivities[activityId];

    return Card.outlined(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(Bike.iconData, color: bike == null ? colorScheme.error : null),
            title: Text(
              bike?.name ?? context.l10n.bikeNotFound,
              style: bike == null ? TextStyle(color: colorScheme.error) : null,
              overflow: TextOverflow.ellipsis,
            ),
            dense: true,
          ),
          ListTile(
            leading: Icon(Setup.iconData, color: resolved == null ? colorScheme.error : null),
            title: Text(
              resolved?.label(context.l10n) ?? context.l10n.setupNotFound,
              style: resolved == null ? TextStyle(color: colorScheme.error) : null,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: appRepository.hasSetupDrift(feedback)
                ? Text(context.l10n.feedbackDetailsOriginally(storedName), style: TextStyle(color: colorScheme.error))
                : null,
            dense: true,
            trailing: resolved == null ? null : const Icon(Icons.chevron_right),
            onTap: resolved == null ? null : () => _openSetup(context, resolved),
          ),
          if (activityId != null)
            ListTile(
              leading: const Icon(SimpleIcons.strava),
              title: Text(activity?.name ?? context.l10n.feedbackDetailsStravaNotSynced, overflow: TextOverflow.ellipsis),
              dense: true,
              trailing: activity == null ? null : const Icon(Icons.chevron_right),
              onTap: activity == null
                  ? null
                  : () => showStravaActivitySheet(context: context, stravaActivity: activity),
            ),
        ],
      ),
    );
  }

  /// One card per reference, newest reference first, the answer on the right.
  List<Widget> _comparisonCards(BuildContext context, {required RideFeedback feedback}) {
    final setups = context.watch<AppRepository>().setups;

    return [
      for (final comparison in feedback.overallComparisons(setups))
        _compactCard(
          context,
          icon: Icons.compare_arrows,
          overline: context.l10n.feedbackFormComparedTo,
          title: setups[comparison.referenceSetupId]?.label(context.l10n) ?? context.l10n.feedbackDeletedSetupTitle,
          trailing: _outcomePill(
            context,
            FeedbackOutcomeLabels.overall(context.l10n)[comparison.outcome]!,
            comparison.outcome,
          ),
        ),
    ];
  }

  Widget _outcomePill(BuildContext context, String label, int outcome) {
    final colors = Theme.of(context).extension<FeedbackOutcomeColors>()!;
    final color = switch (outcome.sign) {
      1 => colors.better,
      -1 => colors.worse,
      _ => colors.neutral,
    };
    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 15),
      ),
    );
  }

  /// Icon, title and an optional trailing answer.
  Widget _compactCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? overline,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Card.outlined(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 20, color: muted),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (overline != null)
                              Text(overline, style: theme.textTheme.labelSmall?.copyWith(color: muted)),
                            Text(
                              title,
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
