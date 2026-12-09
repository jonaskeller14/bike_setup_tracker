import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/app_settings.dart';
import '../../models/bike.dart';
import '../../models/component/component.dart';
import '../../models/component/component_ancestor.dart';
import '../../models/component/installation.dart';
import '../../models/task/task_entry.dart';
import '../../repositories/app_repository.dart';
import '../../services/subscription_service.dart';
import '../../utils/automation_ids.dart';
import '../../utils/component_actions.dart';
import '../../utils/installation_timeline_validation.dart';
import '../../widgets/attachment_row.dart';
import '../../widgets/component_ancestor_display.dart';
import '../../widgets/details_info_card.dart';
import '../../widgets/details_tile_grid.dart';
import '../../widgets/display_data/component_stats_card.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/notes_text.dart';
import '../../widgets/open_tasks_tile.dart';
import '../../widgets/sheets/set_initial_stats.dart';
import 'bike_details_page.dart';
import 'component_analysis_page.dart';
import 'component_history_page.dart';
import 'mounted_components_page.dart';

class ComponentDetailsPage extends StatefulWidget {
  final String componentId;

  const ComponentDetailsPage({super.key, required this.componentId});

  @override
  State<ComponentDetailsPage> createState() => _ComponentDetailsPageState();
}

class _ComponentDetailsPageState extends State<ComponentDetailsPage> {
  @override
  Widget build(BuildContext context) {
    final appSettings = context.watch<AppSettings>();
    final appRepository = context.watch<AppRepository>();
    final subscriptionService = context.watch<SubscriptionService>();
    final l10n = context.l10n;
    final component = appRepository.components[widget.componentId];
    if (component == null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: EmptyStatePlaceholder.error(
            title: l10n.componentDetailsNotFoundTitle,
            subtitle: l10n.componentDetailsNotFoundSubtitle,
          ),
        ),
      );
    }
    final descendants = appRepository.affectedDescendants(component.id);
    final initialStats = initialStatsSummary(component.initialStats, appSettings, l10n);
    final attachments = component.attachments;
    final showStrava = appSettings.enableStrava && subscriptionService.hasStravaEntitlement;

    final bikes = appRepository.bikes;
    final analysisSetupCount = appRepository.view.setups.values
        .where((s) => component.adjustments.any((adj) => s.bikeAdjustmentValues.containsKey(adj.id)))
        .length;
    final taskEntries = appRepository.taskEntries.values
        .where((te) => te.association.componentId == widget.componentId)
        .toList();
    final showHistory = shouldUseInstallationTimeline(
          featureEnabled: appSettings.enableInstallationTimeline,
          installations: component.installations,
        ) ||
        taskEntries.isNotEmpty;

    final infoRows = [
      for (final ancestor in appRepository.componentHierarchy.currentAncestors(component.id))
        _ancestorTile(context, ancestor, bikes),
      if (component.notes != null)
        ListTile(
          leading: const Icon(Icons.notes),
          titleAlignment: ListTileTitleAlignment.titleHeight,
          title: NotesText(component.notes!, maxLines: 10),
          dense: true,
        ),
      if (initialStats != null)
        ListTile(
          leading: const Icon(Icons.start),
          title: Text(l10n.initialStatsChip(initialStats)),
          dense: true,
        ),
      if (attachments.isNotEmpty) AttachmentRow(attachments: attachments),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          spacing: 8,
          children: [
            Icon(component.componentType.getIconData()),
            Expanded(
              child: Text(component.name, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          Semantics(
            container: true,
            identifier: AutomationIds.componentDetailsEdit,
            child: IconButton(
              onPressed: () => ComponentActions.editComponent(context, component: component),
              icon: const Icon(Icons.edit),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showStrava) ComponentStatsCard(componentStats: appRepository.componentStatsOf(component.id)),
              Padding(
                padding: EdgeInsets.fromLTRB(16, showStrava ? 0 : 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    if (infoRows.isNotEmpty) DetailsInfoCard(rows: infoRows),
                    DetailsTileGrid(
                      tiles: [
                        if (appSettings.enableTask) OpenTasksTile.component(componentId: widget.componentId),
                        if (appSettings.enableInstallOnComponent &&
                            (descendants.isNotEmpty || component.latestInstallation is! ComponentInstallation))
                          DetailsTile(
                            icon: const Icon(Component.iconData),
                            title: l10n.detailsSubcomponentsTitle,
                            subtitle: l10n.detailsInstalledCount(descendants.length),
                            pageBuilder: (_) => MountedComponentsPage.component(componentId: widget.componentId),
                          ),
                        DetailsTile(
                          automationId: AutomationIds.componentDetailsAnalysis,
                          icon: const Icon(Icons.insights_rounded),
                          title: l10n.analysisTitle,
                          subtitle: l10n.analysisSetupsCount(analysisSetupCount),
                          pageBuilder: (_) => ComponentAnalysisPage(componentId: widget.componentId),
                        ),
                        if (showHistory)
                          DetailsTile(
                            icon: const Icon(Icons.history),
                            title: l10n.componentDetailsHistory,
                            subtitle: _historySummary(l10n, appRepository, appSettings, component, taskEntries),
                            pageBuilder: (_) => ComponentHistoryPage(componentId: widget.componentId),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The date of the newest entry on [ComponentHistoryPage].
  String _historySummary(
    AppLocalizations l10n,
    AppRepository appRepository,
    AppSettings appSettings,
    Component component,
    List<TaskEntry> taskEntries,
  ) {
    final latest = [
      for (final i in component.installations) (utc: i.dateTimeUTC, local: i.dateTimeLocal),
      for (final change in appRepository.componentHierarchy.inheritedRootChanges(component.id))
        (utc: change.cause.dateTimeUTC, local: change.cause.dateTimeLocal),
      for (final entry in taskEntries) (utc: entry.dateTimeUTC, local: entry.dateTimeLocal),
    ].sortedBy((date) => date.utc).lastOrNull;
    if (latest == null) return l10n.detailsNoHistory;
    if (latest.utc.millisecondsSinceEpoch == 0) return l10n.timelineFromBeginning;
    return l10n.detailsHistoryLastEntry(DateFormat(appSettings.dateFormat, l10n.localeName).format(latest.local));
  }

  Widget _ancestorTile(BuildContext context, ComponentAncestor ancestor, Map<String, Bike> bikes) {
    final missing = ancestor.isMissing(bikes);
    final color = missing ? Theme.of(context).colorScheme.error : null;
    final WidgetBuilder? page = switch (ancestor) {
      BikeAncestor(:final bikeId) when !missing => (_) => BikeDetailsPage(bikeId: bikeId),
      ParentComponentAncestor(:final component) => (_) => ComponentDetailsPage(componentId: component.id),
      _ => null,
    };
    return ListTile(
      leading: Icon(ancestor.iconData, color: color),
      title: Text(ancestor.label(bikes, context.l10n), style: TextStyle(color: color)),
      trailing: page == null ? null : const Icon(Icons.chevron_right),
      onTap: page == null ? null : () => Navigator.push(context, MaterialPageRoute<void>(builder: page)),
      dense: true,
    );
  }
}
