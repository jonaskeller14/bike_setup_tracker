import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/bike.dart';
import '../../repositories/app_repository.dart';
import '../../widgets/empty_state_placeholder.dart';
import '../../widgets/installation_timeline_table.dart';
import '../../widgets/text/app_bar_subtitle_title.dart';
import '../../widgets/tooltips/app_bar_info_action.dart';

class InstallationTimelinePage extends StatelessWidget {
  final String bikeId;

  const InstallationTimelinePage({super.key, required this.bikeId});

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final l10n = context.l10n;

    final bike = appRepository.bikes[bikeId];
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

    return Scaffold(
      appBar: AppBar(
        title: AppBarSubtitleTitle(
          title: l10n.installationTimelineTitle,
          subtitle: bike.name,
          subtitleIcon: Bike.iconData,
        ),
        actions: [AppBarInfoAction(info: l10n.timelineTableInfo)],
      ),
      body: SafeArea(
        child: InstallationTimelineTable(
          bikeId: bikeId,
          componentHierarchy: appRepository.componentHierarchy,
        ),
      ),
    );
  }
}
