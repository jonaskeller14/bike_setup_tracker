import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/bike.dart';
import '../../models/component/component.dart';
import '../../models/component/installation.dart';
import '../../repositories/app_repository.dart';
import '../../utils/component_actions.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/items/component_list_card.dart';
import '../../widgets/text/app_bar_subtitle_title.dart';

/// The components on a bike, or the subcomponents on a component, with a way
/// to add one.
class MountedComponentsPage extends StatelessWidget {
  final String? bikeId;
  final String? componentId;

  const MountedComponentsPage.bike({super.key, required String this.bikeId}) : componentId = null;

  const MountedComponentsPage.component({super.key, required String this.componentId}) : bikeId = null;

  /// The components currently on [bikeId], including those mounted on another
  /// of its components.
  static List<Component> onBike(AppRepository appRepository, String bikeId) => appRepository.components.values
      .where((component) => appRepository.componentHierarchy.currentBike(component.id) == bikeId)
      .toList();

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final l10n = context.l10n;

    final bike = appRepository.bikes[bikeId];
    final parent = appRepository.components[componentId];
    if (bike == null && parent == null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: bikeId != null
              ? EmptyStatePlaceholder.error(
                  title: l10n.bikeDetailsNotFoundTitle,
                  subtitle: l10n.bikeDetailsNotFoundSubtitle,
                )
              : EmptyStatePlaceholder.error(
                  title: l10n.componentDetailsNotFoundTitle,
                  subtitle: l10n.componentDetailsNotFoundSubtitle,
                ),
        ),
      );
    }

    final components = bike != null ? onBike(appRepository, bike.id) : appRepository.affectedDescendants(parent!.id);
    void addComponent() => bike != null
        ? ComponentActions.addComponent(context, initialBike: bike.id)
        : ComponentActions.addComponent(
            context,
            initialInstallations: [Installation.componentSinceBeginning(parentComponentId: parent!.id)],
          );

    return Scaffold(
      appBar: AppBar(
        title: AppBarSubtitleTitle(
          title: bike != null ? l10n.detailsComponentsTitle : l10n.detailsSubcomponentsTitle,
          subtitle: bike?.name ?? parent!.name,
          subtitleIcon: bike != null ? Bike.iconData : parent!.componentType.getIconData(),
        ),
      ),
      body: SafeArea(
        child: components.isEmpty
            ? CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStatePlaceholder(
                      icon: Component.iconData,
                      title: l10n.noComponentsTitle,
                      subtitle: bike != null
                          ? l10n.bikeDetailsNoComponentsSubtitle
                          : l10n.componentDetailsNoSubcomponentsSubtitle,
                      actionLabel: l10n.addComponent,
                      onAction: addComponent,
                    ),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  ...components.map(
                    (component) => ComponentListCard(component: component, showCurrentAdjustmentValues: false),
                  ),
                  Center(
                    child: TextButton.icon(
                      onPressed: addComponent,
                      icon: const Icon(Icons.add),
                      label: Text(l10n.addComponent),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
