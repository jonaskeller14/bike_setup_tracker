import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/app_settings.dart';
import '../../models/component/component.dart';
import '../../models/component/installation.dart';
import '../../repositories/app_repository.dart';
import '../../services/subscription_service.dart';
import '../../utils/automation_ids.dart';
import '../../utils/component_actions.dart';
import '../../utils/installation_timeline_validation.dart';
import '../../widgets/attachment_row.dart';
import '../../widgets/details_navigation_tile.dart';
import '../../widgets/display_data/component_stats_card.dart';
import '../../widgets/display_installation_timeline.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/empty_state_placeholder2.dart';
import '../../widgets/items/component_list_card.dart';
import '../../widgets/notes_text.dart';
import '../../widgets/open_tasks_tile.dart';
import '../../widgets/sheets/set_initial_stats.dart';
import 'component_analysis_page.dart';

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

    final bikes = appRepository.bikes;
    final analysisSetupCount = appRepository.view.setups.values
        .where((s) => component.adjustments.any((adj) => s.bikeAdjustmentValues.containsKey(adj.id)))
        .length;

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
              if (appSettings.enableStrava && subscriptionService.hasStravaEntitlement) ...[
                ComponentStatsCard(componentStats: appRepository.componentStatsOf(component.id)),
                const Divider(height: 1),
              ],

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

              if (component.notes != null || initialStats != null || attachments.isNotEmpty) const Divider(height: 1),

              if (shouldUseInstallationTimeline(
                featureEnabled: appSettings.enableInstallationTimeline,
                installations: component.installations,
              ) || appRepository.taskEntries.values.any((te) => te.association.componentId == widget.componentId)) ...[
                ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(
                    l10n.componentDetailsHistory,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  leading: const Icon(Icons.history),
                  childrenPadding: const EdgeInsets.only(left: 20, right: 16),
                  children: [
                    DisplayInstallationTimeline(
                      component: component,
                      bikes: bikes,
                      components: appRepository.components,
                      hierarchy: appRepository.componentHierarchy,
                      taskEntries: appRepository.taskEntries.values.where(
                        (entry) => entry.association.componentId == component.id,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 1),
              ],

              if (appSettings.enableTask) ...[
                OpenTasksTile.component(componentId: widget.componentId),
                const Divider(height: 1),
              ],

              if (appSettings.enableInstallOnComponent && (descendants.isNotEmpty || component.latestInstallation is! ComponentInstallation)) ...[
                ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: const Icon(Component.iconData),
                  title: Text(
                    l10n.componentDetailsSubcomponentsTitle(descendants.length),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
                  children: [
                    if (descendants.isEmpty) ...[
                      EmptyStatePlaceholder2(
                        iconData: Component.iconData,
                        title: l10n.noComponentsTitle,
                        subtitle: l10n.componentDetailsNoSubcomponentsSubtitle,
                        onTap: () => ComponentActions.addComponent(
                            context,
                            initialInstallations: [Installation.componentSinceBeginning(parentComponentId: component.id)],
                          ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => ComponentActions.addComponent(
                            context,
                            initialInstallations: [Installation.componentSinceBeginning(parentComponentId: component.id)],
                          ),
                          icon: const Icon(Icons.add),
                          label: Text(l10n.addComponent),
                        ),
                      ),
                    ] else ...[
                      ...descendants.map(
                        (descendant) => ComponentListCard(
                          component: descendant,
                          showCurrentAdjustmentValues: false,
                        ),
                      ),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => ComponentActions.addComponent(
                            context,
                            initialInstallations: [Installation.componentSinceBeginning(parentComponentId: component.id)],
                          ),
                          icon: const Icon(Icons.add),
                          label: Text(l10n.addComponent),
                        ),
                      ),
                    ],
                  ],
                ),
                const Divider(height: 1),
              ],

              Semantics(
                container: true,
                identifier: AutomationIds.componentDetailsAnalysis,
                child: DetailsNavigationTile(
                  icon: Icons.insights_rounded,
                  title: l10n.analysisTitle,
                  subtitle: l10n.analysisSetupsCount(analysisSetupCount),
                  pageBuilder: (_) => ComponentAnalysisPage(componentId: widget.componentId),
                ),
              ),
              const Divider(height: 1),
            ],
          ),
        ),
      ),
    );
  }
}
