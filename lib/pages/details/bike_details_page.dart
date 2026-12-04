import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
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
import '../../utils/component_actions.dart';
import '../../utils/test_session_actions.dart';
import '../../widgets/attachment_row.dart';
import '../../widgets/details_navigation_tile.dart';
import '../../widgets/display_data/component_stats_card.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/empty_state_placeholder2.dart';
import '../../widgets/items/component_list_card.dart';
import '../../widgets/items/test_session_tile.dart';
import '../../widgets/notes_text.dart';
import '../../widgets/open_tasks_tile.dart';
import '../../widgets/sheets/set_initial_stats.dart' as initial_stats;
import '../../widgets/sheets/test_session_sheet.dart';
import 'bike_analysis_page.dart';
import 'installation_timeline_page.dart';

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
    final components = appRepository.components.values.where(
      (component) => appRepository.componentHierarchy.currentBike(component.id) == bike.id,
    );
    final stats = appRepository.bikeStats[widget.bikeId] ?? bike.initialStats;
    final initialStatsSummary = initial_stats.initialStatsSummary(bike.initialStats, appSettings, l10n);
    final attachments = bike.attachments;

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
              if (appSettings.enableStrava && subscriptionService.hasStravaEntitlement) ...[
                ComponentStatsCard(componentStats: stats),
                const Divider(height: 1),
              ],

              if (appSettings.enablePerson)
                ListTile(
                  leading: bike.person != null
                      ? const Icon(Person.iconData)
                      : const Icon(Icons.person_off),
                  title: Text(
                    person?.name ?? (bike.person == null ? l10n.bikeDetailsNoRider : l10n.riderNotFound),
                    style: TextStyle(
                      color: bike.person == null || person != null
                          ? null
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                  dense: true,
                ),
              

              if (appSettings.enableStrava && subscriptionService.hasStravaEntitlement)
                ListTile(
                  leading: Badge(
                    label: const Icon(SimpleIcons.strava, size: 11),
                    backgroundColor: Colors.transparent,
                    child: bike.stravaGear != null
                        ? Icon(Icons.link, color: appRepository.stravaGears.containsKey(bike.stravaGear) ? null : Theme.of(context).colorScheme.error)
                        : const Icon(Icons.link_off),
                  ),                
                  title: Text(
                    stravaGear?.name ?? (bike.stravaGear == null ? l10n.bikeDetailsNoStravaGear : l10n.bikeDetailsStravaGearNotFound),
                    style: TextStyle(
                      color: bike.stravaGear == null || stravaGear != null
                          ? null
                          : Theme.of(context).colorScheme.error,
                    ),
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

              if ((appSettings.enableStrava && subscriptionService.hasStravaEntitlement) || appSettings.enablePerson || bike.notes != null || initialStatsSummary != null || attachments.isNotEmpty)
                const Divider(height: 1),

              if (appSettings.enableTask) ...[
                OpenTasksTile.bike(bikeId: widget.bikeId),
                const Divider(height: 1),
              ],

              ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: const Icon(Component.iconData),
                title: Text(
                  l10n.bikeDetailsComponentsTitle(components.length),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                childrenPadding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
                children: [
                  if (components.isEmpty) ...[
                    EmptyStatePlaceholder2(
                      iconData: Component.iconData,
                      title: l10n.noComponentsTitle,
                      subtitle: l10n.bikeDetailsNoComponentsSubtitle,
                      onTap: () => ComponentActions.addComponent(context, initialBike: widget.bikeId),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => ComponentActions.addComponent(context, initialBike: widget.bikeId),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.addComponent),
                      ),
                    ),
                  ] else ...[
                    ...components.map(
                      (component) => ComponentListCard(
                        component: component,
                        showCurrentAdjustmentValues: false,
                      ),
                    ),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => ComponentActions.addComponent(context, initialBike: widget.bikeId),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.addComponent),
                      ),
                    ),
                  ],
                ],
              ),
              const Divider(height: 1),
              if (appSettings.enableRating && showTestSessions) ...[
                _testSessions(context, appRepository, bike),
                const Divider(height: 1),
              ],
              DetailsNavigationTile(
                icon: Icons.insights_rounded,
                title: l10n.analysisTitle,
                subtitle: l10n.analysisSetupsCount(
                  appRepository.setups.values.where((setup) => setup.bike == widget.bikeId).length,
                ),
                pageBuilder: (_) => BikeAnalysisPage(bikeId: widget.bikeId),
              ),
              const Divider(height: 1),
              if (appSettings.enableInstallationTimeline) ...[
                DetailsNavigationTile(
                  icon: Icons.view_timeline_outlined,
                  title: l10n.installationTimelineTitle,
                  pageBuilder: (_) => InstallationTimelinePage(bikeId: widget.bikeId),
                ),
                const Divider(height: 1),
              ],
            ],
          ),
        )
      ),
    );
  }
}
