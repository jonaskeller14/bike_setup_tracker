import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/l10n.dart';
import '../../models/app_settings.dart';
import '../../models/component_stats.dart';

class ComponentStatsCard extends StatefulWidget {
  final ComponentStats componentStats;

  const ComponentStatsCard({super.key, required this.componentStats});

  @override
  State<ComponentStatsCard> createState() => _ComponentStatsCardState();
}

class _ComponentStatsCardState extends State<ComponentStatsCard> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  static const double _iconSize = 20;
  static const double _iconGap = 4;

  /// The `PageView` needs a fixed height; it grows with the text scale, since
  /// a constant one cut off the label line at large text sizes.
  double _pageHeight(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double lineHeight(TextStyle? style) => scaler.scale(style?.fontSize ?? 14) * (style?.height ?? 1.2);
    return (_iconSize + _iconGap + lineHeight(textTheme.titleMedium) + lineHeight(textTheme.labelSmall))
        .ceilToDouble();
  }

  Widget _buildStatItem(BuildContext context, {required IconData icon, required String label, required String value}) {
    final theme = Theme.of(context);
    return Flexible(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: _iconSize, color: theme.colorScheme.secondary),
          const SizedBox(height: _iconGap),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appSettings = context.watch<AppSettings>();
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          SizedBox(
            height: _pageHeight(context),
            child: PageView(
              controller: _pageController,
              onPageChanged: (index) => setState(() {
                unawaited(HapticFeedback.selectionClick());
                _currentPage = index;
              }),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatItem(
                      context,
                      icon: Icons.route,
                      label: context.l10n.initialStatsDistance,
                      value: '${NumberFormat.decimalPattern(context.l10n.localeName).format(AppSettings.convertDistanceFromMeters(widget.componentStats.distance, appSettings.distanceUnit)!.round())} ${appSettings.distanceUnit}',
                    ),
                    _buildStatItem(
                      context,
                      icon: Icons.terrain_outlined,
                      label: context.l10n.taskTriggerTypeElevation,
                      value: '${NumberFormat.decimalPattern(context.l10n.localeName).format(AppSettings.convertElevationFromMeters(widget.componentStats.elevationGain, appSettings.altitudeUnit)!.round())} ${appSettings.altitudeUnit}',
                    ),
                    _buildStatItem(
                      context,
                      icon: Icons.timer_outlined,
                      label: context.l10n.initialStatsMovingTime,
                      value: '${NumberFormat.decimalPattern(context.l10n.localeName).format(widget.componentStats.movingTime.inHours)}h ${widget.componentStats.movingTime.inMinutes.remainder(60)}m',
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatItem(
                      context,
                      icon: Icons.timer_outlined,
                      label: context.l10n.initialStatsElapsedTime,
                      value: '${NumberFormat.decimalPattern(context.l10n.localeName).format(widget.componentStats.elapsedTime.inHours)}h ${widget.componentStats.elapsedTime.inMinutes.remainder(60)}m',
                    ),
                    _buildStatItem(
                      context,
                      icon: Icons.repeat,
                      label: context.l10n.initialStatsActivityCount,
                      value: '${widget.componentStats.activityCount}',
                    ),
                    _buildStatItem(
                      context,
                      icon: Icons.bolt,
                      label: context.l10n.componentStatsKilojoules,
                      value: NumberFormat.decimalPattern(context.l10n.localeName).format(widget.componentStats.kilojoules.round()),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(2, (index) => AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _currentPage == index 
                  ? theme.colorScheme.primary 
                  : theme.colorScheme.primary.withValues(alpha: 0.2),
              ),
            )),
          ),
        ],
      ),
    );
  }
}
