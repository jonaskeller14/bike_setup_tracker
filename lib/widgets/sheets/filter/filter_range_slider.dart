import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../models/filters/numeric_range.dart';
import '../../../utils/filter_actions.dart';

/// A range slider under a header row of [title] and a [valueLabel]. The thumbs
/// follow a drag locally and [onChangeEnd] fires on release only, because every
/// filter change re-pages the activities from the database.
class FilterRangeSlider extends StatefulWidget {
  /// Without a title, the value label takes its place at the start of the row.
  final String? title;
  final RangeValues values;
  final double min;
  final double max;
  final int? divisions;

  /// Gets the thumbs during a drag, `null` otherwise, so the label can show the
  /// stored criterion exactly rather than its thumb positions.
  final String Function(RangeValues? dragging) valueLabel;
  final ValueChanged<RangeValues> onChangeEnd;

  /// Shown at the end of the header row.
  final Widget? trailing;

  const FilterRangeSlider({
    super.key,
    this.title,
    required this.values,
    this.min = 0,
    required this.max,
    this.divisions,
    required this.valueLabel,
    required this.onChangeEnd,
    this.trailing,
  });

  @override
  State<FilterRangeSlider> createState() => _FilterRangeSliderState();
}

class _FilterRangeSliderState extends State<FilterRangeSlider> {
  RangeValues? _dragging;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dragging = _dragging;
    final title = widget.title;
    final trailing = widget.trailing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (title != null) ...[
              Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                widget.valueLabel(dragging),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: title == null
                    ? null
                    : theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            ?trailing,
          ],
        ),
        RangeSlider(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 0),
          values: dragging ?? widget.values,
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          onChanged: (values) => setState(() => _dragging = values),
          onChangeEnd: (values) {
            setState(() => _dragging = null);
            widget.onChangeEnd(values);
          },
        ),
      ],
    );
  }
}

/// A range slider over `min`..`track.max` in the user's [unit], for a [range]
/// held in a base unit that [fromBase] and [toBase] convert. Either end of the
/// track leaves that side of the range open.
class UnitRangeFilter extends StatelessWidget {
  final String label;
  final NumericRange range;
  final String unit;
  final ({double max, double step}) track;

  /// The start of the track, in [unit]. Thumbs snap to `track.step` from here.
  final double min;
  final double? Function(double? value, String unit) fromBase;
  final double? Function(double? value, String unit) toBase;
  final ValueChanged<NumericRange> onChanged;

  const UnitRangeFilter({
    super.key,
    required this.label,
    required this.range,
    required this.unit,
    required this.track,
    this.min = 0,
    required this.fromBase,
    required this.toBase,
    required this.onChanged,
  });

  double _thumb(double? base, {required double open}) {
    final value = fromBase(base, unit);
    if (value == null) return open;
    return (min + ((value - min) / track.step).round() * track.step).clamp(min, track.max).toDouble();
  }

  NumericRange _toRange(RangeValues values) => NumericRange(
    min: values.start <= min ? null : toBase(values.start, unit),
    max: values.end >= track.max ? null : toBase(values.end, unit),
  );

  @override
  Widget build(BuildContext context) {
    return FilterRangeSlider(
      title: label,
      values: RangeValues(_thumb(range.min, open: min), _thumb(range.max, open: track.max)),
      min: min,
      max: track.max,
      divisions: ((track.max - min) / track.step).round(),
      valueLabel: (dragging) =>
          FilterActions.rangeLabel(dragging == null ? range : _toRange(dragging), context.l10n, unit: unit, fromBase: fromBase) ??
          context.l10n.filterAnyValue,
      onChangeEnd: (values) => onChanged(_toRange(values)),
    );
  }
}
