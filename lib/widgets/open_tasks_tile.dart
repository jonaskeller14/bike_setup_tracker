import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/task/task_association.dart';
import '../models/task/task_rule.dart';
import '../pages/details/open_tasks_page.dart';
import '../repositories/app_repository.dart';
import '../utils/automation_ids.dart';
import 'details_tile_grid.dart';

/// The open tasks tile of a bike or component overview: a badge in the
/// colour of the most urgent task and a count per status. Opens
/// [OpenTasksPage].
class OpenTasksTile extends StatelessWidget {
  final TaskAssociation association;

  const OpenTasksTile._({super.key, required this.association});

  factory OpenTasksTile.bike({Key? key, required String bikeId}) =>
      OpenTasksTile._(key: key, association: BikeTaskAssociation(bikeId));

  factory OpenTasksTile.component({Key? key, required String componentId}) =>
      OpenTasksTile._(key: key, association: ComponentTaskAssociation(componentId));

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final openTasks = openTasksOf(appRepository, association);
    final count = openTasks.length;
    final aggregatedStatus = appRepository.getAggregatedTaskStatus(openTasks.map((t) => t.rule));

    return DetailsTile(
      automationId: AutomationIds.openTasks,
      icon: Badge.count(
        count: count,
        isLabelVisible: count > 0,
        backgroundColor: aggregatedStatus.getStatusColor(context),
        child: const Icon(Icons.checklist),
      ),
      title: context.l10n.taskOpenTasksTitle,
      subtitle: _summary(context.l10n, openTasks),
      pageBuilder: (_) => OpenTasksPage(association: association),
    );
  }

  /// "2 overdue · 1 due"; only when nothing needs doing yet, the upcoming count.
  static String _summary(AppLocalizations l10n, List<TaskRuleWithStatus> openTasks) {
    if (openTasks.isEmpty) return l10n.taskOpenEmptyTitle;
    int countOf(TaskStatusType type) => openTasks.where((t) => t.status.type == type).length;
    final overdue = countOf(TaskStatusType.overdue);
    final due = countOf(TaskStatusType.due);
    if (overdue == 0 && due == 0) return l10n.detailsTasksUpcoming(openTasks.length);
    return [
      if (overdue > 0) l10n.detailsTasksOverdue(overdue),
      if (due > 0) l10n.detailsTasksDue(due),
    ].join(' · ');
  }
}
