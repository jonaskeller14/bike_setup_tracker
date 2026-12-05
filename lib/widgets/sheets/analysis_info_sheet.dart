import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../display_data/setup_chart_switcher.dart';
import '../initial_changed_value_legend.dart';
import 'sheet_header.dart';

/// How to read the analysis page: one swipeable page per chart, opened on
/// [selectedChart], and below it the setup table with its value colours.
/// [chartInfo] lists the offered charts in segment order.
Future<void> showAnalysisInfoSheet(
  BuildContext context, {
  required Map<SetupChartType, String> chartInfo,
  required SetupChartType selectedChart,
  required String tableTitle,
  required String tableInfo,
  required bool showDangling,
}) {
  return showModalBottomSheet<void>(
    useSafeArea: true,
    isScrollControlled: true,
    context: context,
    builder: (_) => AnalysisInfoSheet(
      chartInfo: chartInfo,
      selectedChart: selectedChart,
      tableTitle: tableTitle,
      tableInfo: tableInfo,
      showDangling: showDangling,
    ),
  );
}

class AnalysisInfoSheet extends StatefulWidget {
  final Map<SetupChartType, String> chartInfo;
  final SetupChartType selectedChart;
  final String tableTitle;
  final String tableInfo;
  final bool showDangling;

  const AnalysisInfoSheet({
    super.key,
    required this.chartInfo,
    required this.selectedChart,
    required this.tableTitle,
    required this.tableInfo,
    required this.showDangling,
  });

  @override
  State<AnalysisInfoSheet> createState() => _AnalysisInfoSheetState();
}

class _AnalysisInfoSheetState extends State<AnalysisInfoSheet> {
  late final List<SetupChartType> _charts = widget.chartInfo.keys.toList();
  late int _currentPage = _charts.indexOf(widget.selectedChart).clamp(0, _charts.length - 1);
  late final PageController _pageController = PageController(initialPage: _currentPage);

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Widget _chartPage(BuildContext context, SetupChartType chart) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          _heading(context, chart.icon, chart.title(context.l10n)),
          Text(widget.chartInfo[chart]!, style: _muted(context)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pages = [for (final chart in _charts) _chartPage(context, chart)];

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: context.l10n.analysisInfoTitle, titleMaxLines: 2),
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // A PageView needs a fixed height: the invisible copies size
                  // it to the tallest page, whatever the text length and scale.
                  Stack(
                    children: [
                      for (final page in pages)
                        Visibility(
                          visible: false,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: page,
                        ),
                      Positioned.fill(
                        child: PageView(
                          controller: _pageController,
                          onPageChanged: (index) => setState(() {
                            unawaited(HapticFeedback.selectionClick());
                            _currentPage = index;
                          }),
                          children: pages,
                        ),
                      ),
                    ],
                  ),
                  if (pages.length > 1) ...[
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        pages.length,
                        (index) => AnimatedContainer(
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
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        _heading(context, Icons.table_rows_outlined, widget.tableTitle),
                        Text(widget.tableInfo, style: _muted(context)),
                        const SizedBox(height: 4),
                        Text(context.l10n.legendTitle, style: theme.textTheme.titleSmall),
                        for (final (:color, :label, :hint) in InitialChangedValueLegend.entries(
                          context,
                          showDangling: widget.showDangling,
                        ))
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 12,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                                ),
                              ),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '$label\n',
                                        style: TextStyle(
                                          color: theme.colorScheme.onSurface,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      TextSpan(text: hint),
                                    ],
                                  ),
                                  style: _muted(context),
                                ),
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
        ],
      ),
    );
  }

  TextStyle? _muted(BuildContext context) {
    final theme = Theme.of(context);
    return theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
  }

  Widget _heading(BuildContext context, IconData icon, String text) {
    final theme = Theme.of(context);
    return Row(
      spacing: 8,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.secondary),
        Expanded(
          child: Text(text, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}
