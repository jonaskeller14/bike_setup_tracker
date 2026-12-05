import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/adjustment_value_text.dart';
import '../../l10n/entity_names.dart';
import '../../l10n/l10n.dart';
import '../../models/adjustment/adjustment.dart';
import '../../models/app_settings.dart';
import '../../models/setup.dart';
import '../../theme.dart';
import '../../utils/automation_ids.dart';
import '../../utils/localized_number.dart';
import '../../utils/table_column.dart';
import '../empty_state_placeholder.dart';

// More would make the tooltip taller than the chart, so it couldn't stay inside.
const _maxTooltipValues = 5;

class SetupLineChart extends StatefulWidget {
  final List<TableColumn> activeColumns;
  final List<Setup> setups;
  final List<Setup> selectedSetups;
  final bool showDateAxisLabels;
  final TableColumn? selectedLineChartColumn;
  final AdjustmentValue? Function(Setup setup, TableColumn column) valueFor;
  final Adjustment? Function(TableColumn column) adjustmentFor;
  final String Function(TableColumn column) columnLabel;
  final ValueChanged<TableColumn?> onSelectedColumnChanged;
  final ValueChanged<TableColumn> onColumnRemoved;

  const SetupLineChart({
    super.key,
    required this.activeColumns,
    required this.setups,
    required this.selectedSetups,
    required this.showDateAxisLabels,
    required this.selectedLineChartColumn,
    required this.valueFor,
    required this.adjustmentFor,
    required this.columnLabel,
    required this.onSelectedColumnChanged,
    required this.onColumnRemoved,
  });

  @override
  State<StatefulWidget> createState() => _SetupLineChartState();
}

class _SetupLineChartState extends State<SetupLineChart> {
  int? _touchedLineChartSpotX;

  static const List<List<int>?> _dashPatterns = [
    null,
    [6, 3],
    [2, 2],
    [10, 4, 2, 4],
  ];

  @override
  Widget build(BuildContext context) {
    final appSettings = context.read<AppSettings>();

    final activeChartColumns = widget.activeColumns.where((column) {
      final adjustment = widget.adjustmentFor(column);
      return adjustment is StepAdjustment || adjustment is NumericalAdjustment;
    }).toList();

    if (activeChartColumns.isEmpty) {
      return EmptyStatePlaceholder(
        icon: Icons.show_chart,
        title: context.l10n.chartNoAdjustmentsTitle,
        subtitle: context.l10n.chartTrendNoColumnsSubtitle,
      );
    }
    if (widget.setups.isEmpty) {
      return EmptyStatePlaceholder(
        icon: Icons.show_chart,
        title: context.l10n.chartNoDataTitle,
        subtitle: context.l10n.chartNoDataSubtitle,
      );
    }
    if (widget.selectedSetups.isEmpty) {
      return EmptyStatePlaceholder(
        icon: Icons.show_chart,
        title: context.l10n.chartNoSetupsSelectedTitle,
        subtitle: context.l10n.chartNoSetupsSelectedSubtitle,
      );
    }

    final validColumns = activeChartColumns.where((column) {
      return widget.selectedSetups.any((setup) => widget.valueFor(setup, column)?.asNum != null);
    }).toList();

    if (validColumns.isEmpty) {
      return EmptyStatePlaceholder(
        icon: Icons.show_chart,
        title: context.l10n.chartNoNumericalTitle,
        subtitle: context.l10n.chartNoNumericalSubtitle,
      );
    }

    final chartSetups = widget.selectedSetups;

    if (chartSetups.length < 2) {
      return EmptyStatePlaceholder(
        icon: Icons.show_chart,
        title: context.l10n.chartLineNotEnoughTitle,
        subtitle: context.l10n.chartLineNotEnoughSubtitle,
      );
    }

    final lineChartColors = chartColors(Theme.of(context).colorScheme.primary, validColumns.length);
    final effectiveSelectedColumn = validColumns.contains(widget.selectedLineChartColumn)
        ? widget.selectedLineChartColumn
        : null;

    return Column(
      children: [
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          height: 300,
          child: LineChart(
            LineChartData(
              lineBarsData: validColumns.mapIndexed((index, column) {
                final isSelected = effectiveSelectedColumn == null || effectiveSelectedColumn == column;
                final color = lineChartColors[index];
                return LineChartBarData(
                  spots: chartSetups.asMap().entries.map((entry) {
                    final val = widget.valueFor(entry.value, column)?.asNum;
                    return FlSpot(entry.key.toDouble(), val?.toDouble() ?? 0.0);
                  }).toList(),
                  isCurved: false,
                  color: isSelected ? color : color.withValues(alpha: 0.15),
                  barWidth: isSelected ? 3 : 1.5,
                  dotData: FlDotData(show: isSelected),
                  dashArray: _dashPatterns[index % _dashPatterns.length],
                );
              }).toList(),
              titlesData: FlTitlesData(
                bottomTitles: widget.showDateAxisLabels
                    ? AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: 1,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (value != index || (index != 0 && index != chartSetups.length - 1)) {
                              return const SizedBox.shrink();
                            }

                            return SideTitleWidget(
                              meta: meta,
                              child: FractionalTranslation(
                                translation: Offset(index == 0 ? 0.5 : -0.5, 0),
                                child: Text(
                                  DateFormat(appSettings.dateFormat, context.l10n.localeName).format(chartSetups[index].datetimeLocal),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            );
                          },
                        ),
                      )
                    : const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (value, meta) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: Text(
                          value.truncateToDouble() == value ? value.toInt().toString() : formatLocalizedDouble(value, fractionDigits: 1, locale: context.l10n.localeName),
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.right,
                        ),
                      );
                    },
                  ),
                ),
              ),
              gridData: FlGridData(
                show: true,
                getDrawingHorizontalLine: (value) =>
                    FlLine(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1),
                getDrawingVerticalLine: (value) =>
                    FlLine(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1),
              ),
              borderData: FlBorderData(
                show: true,
                border: Border(
                  left: BorderSide(color: Theme.of(context).colorScheme.outline),
                  bottom: BorderSide(color: Theme.of(context).colorScheme.outline),
                  top: BorderSide.none,
                  right: BorderSide.none,
                ),
              ),
              lineTouchData: LineTouchData(
                enabled: true,
                touchCallback: (FlTouchEvent event, LineTouchResponse? response) {
                  final spots = response?.lineBarSpots;
                  if (event is FlTapDownEvent && spots != null && spots.isNotEmpty) {
                    unawaited(HapticFeedback.selectionClick());
                  } else if (event is FlPanUpdateEvent && spots != null && spots.isNotEmpty) {
                    final xIndex = spots.first.x.toInt();
                    if (_touchedLineChartSpotX != xIndex) {
                      _touchedLineChartSpotX = xIndex;
                      unawaited(HapticFeedback.selectionClick());
                    }
                  } else if (event is FlPanEndEvent || event is FlTapUpEvent) {
                    _touchedLineChartSpotX = null;
                  }
                },
                getTouchedSpotIndicator: (LineChartBarData barData, List<int> spotIndexes) {
                  return spotIndexes.map((index) {
                    return TouchedSpotIndicatorData(
                      FlLine(color: barData.color?.withValues(alpha: 0.5), strokeWidth: 2),
                      FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                          radius: 6,
                          color: barData.color ?? Theme.of(context).colorScheme.primary,
                          strokeWidth: 2,
                          strokeColor: Theme.of(context).colorScheme.surface,
                        ),
                      ),
                    );
                  }).toList();
                },
                touchTooltipData: LineTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (touchedSpot) => Theme.of(context).colorScheme.surfaceContainerHighest,
                  getTooltipItems: (touchedSpots) {
                    // fl_chart sorts touchedSpots by distance to the touch, so bar 0 isn't necessarily first.
                    final shownSpots = effectiveSelectedColumn == null
                        ? touchedSpots.take(_maxTooltipValues).toList()
                        : touchedSpots.where((spot) => validColumns[spot.barIndex] == effectiveSelectedColumn).toList();
                    final hiddenCount = effectiveSelectedColumn == null ? touchedSpots.length - shownSpots.length : 0;
                    return touchedSpots.map((barSpot) {
                      final shownIndex = shownSpots.indexOf(barSpot);
                      if (shownIndex == -1) return null;
                      final column = validColumns[barSpot.barIndex];
                      final adjustment = widget.adjustmentFor(column);
                      final columnName = widget.columnLabel(column);
                      final unit = adjustment?.unit?.label ?? "";
                      final formattedY = NumericalValue(barSpot.y).displayText(context.l10n);

                      final tooltipStyle = Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: barSpot.bar.color ?? Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      );
                      final more = [
                        if (shownIndex == shownSpots.length - 1 && hiddenCount > 0)
                          TextSpan(
                            text: '\n${context.l10n.plusMore(hiddenCount)}',
                            style: tooltipStyle.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                      ];

                      if (shownIndex == 0) {
                        final setup = chartSetups[barSpot.x.toInt()];
                        final dateStr = DateFormat(appSettings.dateFormat, context.l10n.localeName).format(setup.datetimeLocal);
                        return LineTooltipItem(
                          '${setup.label(context.l10n)}\n',
                          tooltipStyle.copyWith(color: Theme.of(context).colorScheme.onSurface),
                          children: [
                            TextSpan(
                              text: '$dateStr\n',
                              style: tooltipStyle.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.normal,
                                fontSize: 10,
                              ),
                            ),
                            TextSpan(
                              text: '$columnName: $formattedY${unit.isNotEmpty ? " $unit" : ""}',
                              style: tooltipStyle,
                            ),
                            ...more,
                          ],
                        );
                      }

                      return LineTooltipItem(
                        '$columnName: $formattedY${unit.isNotEmpty ? " $unit" : ""}',
                        tooltipStyle,
                        children: more,
                      );
                    }).toList();
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: validColumns.mapIndexed((index, column) {
              final isSelected = effectiveSelectedColumn == column;
              final isDimmed = effectiveSelectedColumn != null && !isSelected;
              final color = lineChartColors[index];
              final dashArray = _dashPatterns[index % _dashPatterns.length];
              final columnName = widget.columnLabel(column);

              final entry = InkWell(
                onTap: () {
                  unawaited(HapticFeedback.selectionClick());
                  widget.onSelectedColumnChanged(
                    widget.selectedLineChartColumn == column ? null : column,
                  );
                },
                onLongPress: () {
                  unawaited(HapticFeedback.selectionClick());
                  widget.onColumnRemoved(column);
                },
                borderRadius: BorderRadius.circular(8),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isSelected ? color.withValues(alpha: 0.1) : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      Opacity(
                        opacity: isDimmed ? 0.3 : 1.0,
                        child: CustomPaint(
                          size: const Size(24, 12),
                          painter: _DashLinePainter(color: color, dashArray: dashArray),
                        ),
                      ),
                      Flexible(
                        child: Opacity(
                          opacity: isDimmed ? 0.3 : 1.0,
                          child: Text(
                            columnName,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? color : null,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
              return Semantics(container: true, identifier: AutomationIds.lineChartLegend(index), child: entry);
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _DashLinePainter extends CustomPainter {
  final Color color;
  final List<int>? dashArray;

  _DashLinePainter({required this.color, this.dashArray});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    if (dashArray == null) {
      canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), paint);
    } else {
      double currentX = 0;
      int i = 0;
      while (currentX < size.width) {
        final double dashLen = dashArray![i % dashArray!.length].toDouble();
        final double spaceLen = dashArray![(i + 1) % dashArray!.length].toDouble();

        final double endX = (currentX + dashLen).clamp(0, size.width);
        canvas.drawLine(Offset(currentX, size.height / 2), Offset(endX, size.height / 2), paint);

        currentX += dashLen + spaceLen;
        i += 2;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
