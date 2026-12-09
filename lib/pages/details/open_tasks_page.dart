import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/bike.dart';
import '../../models/task/task_association.dart';
import '../../models/task/task_rule.dart';
import '../../repositories/app_repository.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/items/task_rule_list_card.dart';
import '../../widgets/text/app_bar_subtitle_title.dart';
import '../forms/task_rule_page.dart';

/// The open tasks of a bike (including its components) or of one component.
List<TaskRuleWithStatus> openTasksOf(AppRepository appRepository, TaskAssociation association) => switch (association) {
  BikeTaskAssociation(:final id) => appRepository.openTaskRulesForBike(id),
  ComponentTaskAssociation(:final id) => appRepository.openTaskRulesForComponent(id),
  GeneralTaskAssociation() => const [],
};

class OpenTasksPage extends StatelessWidget {
  final TaskAssociation association;

  const OpenTasksPage({super.key, required this.association})
    : assert(association is! GeneralTaskAssociation, 'Open tasks belong to a bike or a component');

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final l10n = context.l10n;

    final (String? name, IconData? icon) = switch (association) {
      BikeTaskAssociation(:final id) => (appRepository.bikes[id]?.name, Bike.iconData),
      ComponentTaskAssociation(:final id) => (
        appRepository.components[id]?.name,
        appRepository.components[id]?.componentType.getIconData(),
      ),
      GeneralTaskAssociation() => (null, null),
    };
    if (name == null) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: association is BikeTaskAssociation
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

    final openTasks = openTasksOf(appRepository, association);
    return Scaffold(
      appBar: AppBar(
        title: AppBarSubtitleTitle(title: l10n.taskOpenTasksTitle, subtitle: name, subtitleIcon: icon),
      ),
      body: SafeArea(
        child: openTasks.isEmpty
            ? CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStatePlaceholder(
                      icon: Icons.checklist,
                      title: l10n.taskOpenEmptyTitle,
                      subtitle: l10n.taskOpenEmptySubtitle,
                      actionLabel: l10n.taskAdd,
                      onAction: () => _addTaskRule(context, appRepository),
                    ),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  ...openTasks.map(
                    (t) => TaskRuleListCard(
                      taskRuleId: t.rule.id,
                      heroTag: 'open-task-card-${t.rule.id}',
                    ),
                  ),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => _addTaskRule(context, appRepository),
                      icon: const Icon(Icons.add),
                      label: Text(l10n.taskAdd),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _addTaskRule(BuildContext context, AppRepository appRepository) async {
    final newTaskRule = await Navigator.push<TaskRule>(
      context,
      MaterialPageRoute(
        builder: (context) => switch (association) {
          BikeTaskAssociation(:final id) => TaskRulePage.addForBike(bikeId: id),
          ComponentTaskAssociation(:final id) => TaskRulePage.addForComponent(componentId: id),
          GeneralTaskAssociation() => throw StateError('Open tasks belong to a bike or a component'),
        },
      ),
    );
    if (newTaskRule == null) return;
    await appRepository.addTaskRules([newTaskRule]);
  }
}
