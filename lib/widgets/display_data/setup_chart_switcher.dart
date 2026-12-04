import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

enum SetupChartType {
  line,
  radial,
  histogram;

  /// The chart to show for this choice: the line chart stands in for a
  /// histogram that isn't offered.
  SetupChartType shown({required bool hasHistogram}) =>
      this == SetupChartType.histogram && !hasHistogram ? SetupChartType.line : this;

  String title(AppLocalizations l10n) => switch (this) {
    SetupChartType.line => l10n.chartLineTitle,
    SetupChartType.radial => l10n.chartRadialTitle,
    SetupChartType.histogram => l10n.chartHistogramTitle,
  };
}

/// One chart at a time on the analysis pages: a segmented button to switch,
/// and the chart itself. Histogram is only offered when [histogram] is given.
class SetupChartSwitcher extends StatelessWidget {
  /// Below this width the segments drop their icons so the labels fit.
  static const double _iconMinWidth = 400;

  final SetupChartType selected;
  final ValueChanged<SetupChartType> onSelected;
  final WidgetBuilder line;
  final WidgetBuilder radial;
  final WidgetBuilder? histogram;

  const SetupChartSwitcher({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.line,
    required this.radial,
    this.histogram,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = selected.shown(hasHistogram: histogram != null);
    final builder = switch (shown) {
      SetupChartType.line => line,
      SetupChartType.radial => radial,
      SetupChartType.histogram => histogram!,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showIcons = constraints.maxWidth >= _iconMinWidth;
              ButtonSegment<SetupChartType> segment(SetupChartType type, IconData icon, String label) => ButtonSegment(
                value: type,
                icon: showIcons ? Icon(icon) : null,
                tooltip: showIcons ? null : type.title(l10n),
                // Scaled down rather than cut off, e.g. "Histogramm" at 320 px.
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
              );
              return SizedBox(
                width: double.infinity,
                child: SegmentedButton<SetupChartType>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: [
                    segment(SetupChartType.line, Icons.show_chart, l10n.chartSegmentLine),
                    segment(SetupChartType.radial, Icons.radar, l10n.chartSegmentRadial),
                    if (histogram != null)
                      segment(SetupChartType.histogram, Icons.bar_chart, l10n.chartSegmentHistogram),
                  ],
                  selected: {shown},
                  onSelectionChanged: (selection) => onSelected(selection.single),
                ),
              );
            },
          ),
        ),
        builder(context),
      ],
    );
  }
}
