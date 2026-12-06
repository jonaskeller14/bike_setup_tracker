import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../sticky_section.dart';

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

  IconData get icon => switch (this) {
    SetupChartType.line => Icons.show_chart,
    SetupChartType.radial => Icons.radar,
    SetupChartType.histogram => Icons.bar_chart,
  };
}

/// One chart at a time on the analysis pages: a segmented button to switch,
/// pinned while its chart scrolls by, and the chart itself. Histogram is only
/// offered when [histogram] is given. Must sit inside a vertical scrollable.
class SetupChartSwitcher extends StatelessWidget {
  static const Duration _switchDuration = Duration(milliseconds: 250);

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
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : _switchDuration;

    ButtonSegment<SetupChartType> segment(SetupChartType type, String label) => ButtonSegment(
      value: type,
      icon: Icon(type.icon),
      // Scaled down rather than cut off, e.g. "Histogramm" at 320 px.
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    );

    return StickySection(
      header: ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<SetupChartType>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                segment(SetupChartType.line, l10n.chartSegmentLine),
                segment(SetupChartType.radial, l10n.chartSegmentRadial),
                if (histogram != null) segment(SetupChartType.histogram, l10n.chartSegmentHistogram),
              ],
              selected: {shown},
              onSelectionChanged: (selection) => onSelected(selection.single),
            ),
          ),
        ),
      ),
      // Charts and their empty states differ in height; resizing smoothly
      // while the old chart fades out shows that only this part changes and
      // the table below stays.
      content: AnimatedSize(
        duration: duration,
        curve: Curves.easeInOut,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: duration,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: KeyedSubtree(key: ValueKey(shown), child: builder(context)),
        ),
      ),
    );
  }
}
