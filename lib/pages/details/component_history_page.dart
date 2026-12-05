import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../repositories/app_repository.dart';
import '../../widgets/display_installation_timeline.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/text/app_bar_subtitle_title.dart';

/// A component's installations and completed tasks, newest first.
class ComponentHistoryPage extends StatelessWidget {
  final String componentId;

  const ComponentHistoryPage({super.key, required this.componentId});

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final l10n = context.l10n;

    final component = appRepository.components[componentId];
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

    return Scaffold(
      appBar: AppBar(
        title: AppBarSubtitleTitle(
          title: l10n.componentDetailsHistory,
          subtitle: component.name,
          subtitleIcon: component.componentType.getIconData(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 16),
          child: DisplayInstallationTimeline(
            component: component,
            bikes: appRepository.bikes,
            components: appRepository.components,
            hierarchy: appRepository.componentHierarchy,
            taskEntries: appRepository.taskEntries.values.where(
              (entry) => entry.association.componentId == component.id,
            ),
          ),
        ),
      ),
    );
  }
}
