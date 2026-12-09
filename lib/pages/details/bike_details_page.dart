import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../icons/simple_icons.dart';
import '../../l10n/l10n.dart';
import '../../models/app_settings.dart';
import '../../models/bike.dart';
import '../../models/component/component.dart';
import '../../models/feedback/test_session.dart';
import '../../models/person.dart';
import '../../repositories/app_repository.dart';
import '../../services/subscription_service.dart';
import '../../utils/bike_actions.dart';
import '../../utils/installation_timeline_intervals.dart';
import '../../utils/test_session_actions.dart';
import '../../widgets/attachment_row.dart';
import '../../widgets/details_info_card.dart';
import '../../widgets/details_tile_grid.dart';
import '../../widgets/display_data/component_stats_card.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/empty_state_placeholder2.dart';
import '../../widgets/items/test_session_tile.dart';
import '../../widgets/notes_text.dart';
import '../../widgets/open_tasks_tile.dart';
import '../../widgets/sheets/set_initial_stats.dart' as initial_stats;
import '../../widgets/sheets/test_session_sheet.dart';
import 'bike_analysis_page.dart';
import 'installation_timeline_page.dart';
import 'mounted_components_page.dart';

class BikeDetailsPage extends StatefulWidget {
  final String bikeId;

  const BikeDetailsPage({super.key, required this.bikeId});

  @override
  State<BikeDetailsPage> createState() => _BikeDetailsPageState();
}

class _BikeDetailsPageState extends State<BikeDetailsPage> {
  static const bool showTestSessions = false;

  Widget _testSessions(BuildContext context, AppRepository appRepository, Bike bike) {
    final l10n = context.l10n;
    final sessions = appRepository.testSessions.values
        .where((session) => session.bike == bike.id)
        .sorted((a, b) => b.startedAtUTC.compareTo(a.startedAtUTC));

    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      leading: const Icon(TestSession.iconData),
      title: Text(
        l10n.bikeDetailsTestSessionsTitle(sessions.length),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
      childrenPadding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
      children: [
        if (sessions.isEmpty) ...[
          EmptyStatePlaceholder2(
            iconData: TestSession.iconData,
            title: l10n.bikeDetailsNoTestSessionsTitle,
            subtitle: l10n.bikeDetailsNoTestSessionsSubtitle,
            onTap: () => unawaited(TestSessionActions.startSession(context, initialBike: bike)),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => unawaited(TestSessionActions.startSession(context, initialBike: bike)),
              icon: const Icon(Icons.add),
              label: Text(l10n.startTestSession),
            ),
          ),
        ] else ...[
          for (final session in sessions)
            Card(
              key: ValueKey(session.id),
              margin: const EdgeInsets.symmetric(vertical: 4.0),
              clipBehavior: Clip.antiAlias, // Borderradius for InkWell
              child: TestSessionTile(
                session: session,
                onTap: () => unawaited(showTestSessionSheet(context: context, sessionId: session.id)),
              ),
            ),
          Center(
            child: TextButton.icon(
              onPressed: () => unawaited(TestSessionActions.startSession(context, initialBike: bike)),
              icon: const Icon(Icons.add),
              label: Text(l10n.startTestSession),
            ),
          ),
        ],
      ],
    );
  }

  String _timelineSummary(AppLocalizations l10n, AppRepository appRepository, AppSettings appSettings) {
    final hierarchy = appRepository.componentHierarchy;
    final intervals = effectiveBikeIntervals(hierarchy, hierarchy.components.values, widget.bikeId);
    if (intervals.isEmpty) return l10n.detailsNoHistory;
    final lastChange = lastIntervalChangeLocal(intervals);
    if (lastChange == null) return l10n.detailsTimelineNoChanges;
    return l10n.detailsTimelineLastChange(DateFormat(appSettings.dateFormat, l10n.localeName).format(lastChange));
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = context.watch<AppSettings>();
    final appRepository = context.watch<AppRepository>();
    final subscriptionService = context.watch<SubscriptionService>();
    final l10n = context.l10n;

    final bike = appRepository.bikes[widget.bikeId];
    if (bike == null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: EmptyStatePlaceholder.error(
            title: l10n.bikeDetailsNotFoundTitle,
            subtitle: l10n.bikeDetailsNotFoundSubtitle,
          ),
        ),
      );
    }

    final person = appRepository.persons[bike.person];
    final stravaGear = appRepository.stravaGears[bike.stravaGear];
    final showStrava = appSettings.enableStrava && subscriptionService.hasStravaEntitlement;
    final stats = appRepository.bikeStats[widget.bikeId] ?? bike.initialStats;
    final initialStatsSummary = initial_stats.initialStatsSummary(bike.initialStats, appSettings, l10n);
    final attachments = bike.attachments;
    final errorColor = Theme.of(context).colorScheme.error;

    final infoRows = [
      if (appSettings.enablePerson && bike.person != null)
        ListTile(
          leading: const Icon(Person.iconData),
          title: Text(
            person?.name ?? l10n.riderNotFound,
            style: TextStyle(color: person == null ? errorColor : null),
          ),
          dense: true,
        ),
      if (showStrava)
        ListTile(
          leading: Badge(
            label: const Icon(SimpleIcons.strava, size: 11),
            backgroundColor: Colors.transparent,
            child: bike.stravaGear != null
                ? Icon(Icons.link, color: stravaGear == null ? errorColor : null)
                : const Icon(Icons.link_off),
          ),
          title: Text(
            stravaGear?.name ?? (bike.stravaGear == null ? l10n.bikeDetailsNoStravaGear : l10n.bikeDetailsStravaGearNotFound),
            style: TextStyle(color: bike.stravaGear == null || stravaGear != null ? null : errorColor),
          ),
          dense: true,
        ),
      if (bike.notes != null)
        ListTile(
          leading: const Icon(Icons.notes),
          titleAlignment: ListTileTitleAlignment.titleHeight,
          title: NotesText(bike.notes!, maxLines: 10),
          dense: true,
        ),
      if (initialStatsSummary != null)
        ListTile(
          leading: const Icon(Icons.start),
          title: Text(l10n.initialStatsChip(initialStatsSummary)),
          dense: true,
        ),
      if (attachments.isNotEmpty) AttachmentRow(attachments: attachments),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          spacing: 8,
          children: [
            const Icon(Bike.iconData),
            Expanded(
              child: Text(bike.name, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => BikeActions.editBike(context, bike: bike),
            icon: const Icon(Icons.edit),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showStrava) ComponentStatsCard(componentStats: stats),
              Padding(
                padding: EdgeInsets.fromLTRB(16, showStrava ? 0 : 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    if (infoRows.isNotEmpty) DetailsInfoCard(rows: infoRows),
                    DetailsTileGrid(
                      tiles: [
                        if (appSettings.enableTask) OpenTasksTile.bike(bikeId: widget.bikeId),
                        DetailsTile(
                          icon: const Icon(Component.iconData),
                          title: l10n.detailsComponentsTitle,
                          subtitle: l10n.detailsInstalledCount(
                            MountedComponentsPage.onBike(appRepository, widget.bikeId).length,
                          ),
                          pageBuilder: (_) => MountedComponentsPage.bike(bikeId: widget.bikeId),
                        ),
                        DetailsTile(
                          icon: const Icon(Icons.insights_rounded),
                          title: l10n.analysisTitle,
                          subtitle: l10n.analysisSetupsCount(
                            appRepository.setups.values.where((setup) => setup.bike == widget.bikeId).length,
                          ),
                          pageBuilder: (_) => BikeAnalysisPage(bikeId: widget.bikeId),
                        ),
                        if (appSettings.enableInstallationTimeline)
                          DetailsTile(
                            icon: const Icon(Icons.view_timeline_outlined),
                            title: l10n.installationTimelineTitle,
                            subtitle: _timelineSummary(l10n, appRepository, appSettings),
                            pageBuilder: (_) => InstallationTimelinePage(bikeId: widget.bikeId),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (appSettings.enableRating && showTestSessions) ...[
                const Divider(height: 1),
                _testSessions(context, appRepository, bike),
                const Divider(height: 1),
              ],
            ],
          ),
        )
      ),
    );
  }
}
