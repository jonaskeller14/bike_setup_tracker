import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import '../l10n/l10n.dart';
import '../theme.dart';

class InitialChangedValueLegend extends StatelessWidget {
  @Preview(name: "InitialChangedValueLegend")
  const InitialChangedValueLegend({super.key, this.showDangling = false});

  final bool showDangling;

  /// Each value colour with its name and what it means.
  static List<({Color color, String label, String hint})> entries(BuildContext context, {bool showDangling = false}) {
    final highlights = Theme.of(context).extension<ValueHighlightColors>();
    final l10n = context.l10n;
    return [
      (color: highlights?.initial ?? Colors.green, label: l10n.legendInitialValue, hint: l10n.legendInitialValueHint),
      (color: highlights?.changed ?? Colors.orange, label: l10n.legendChangedValue, hint: l10n.legendChangedValueHint),
      if (showDangling)
        (
          color: Theme.of(context).colorScheme.error,
          label: l10n.legendDanglingValue,
          hint: l10n.legendDanglingValueHint,
        ),
    ];
  }

  /// The legend as lines of a section's info tooltip, which has no room
  /// for widgets.
  static InlineSpan tooltipSpan(BuildContext context, {bool showDangling = false}) {
    return TextSpan(
      children: [
        for (final (i, (:color, label: text, hint: _)) in entries(context, showDangling: showDangling).indexed) ...[
          if (i > 0) const TextSpan(text: '\n'),
          TextSpan(text: '●  ', style: TextStyle(color: color)),
          TextSpan(text: text),
        ],
      ],
    );
  }

  Widget _buildLegendItem(BuildContext context, Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Flexible(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final highlights = Theme.of(context).extension<ValueHighlightColors>();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: Center(
        child: Wrap(
          spacing: 30.0,
          runSpacing: 4.0,
          children: <Widget>[
            _buildLegendItem(
              context,
              highlights?.initial ?? Colors.green,
              context.l10n.legendInitialValue,
            ),
            _buildLegendItem(
              context,
              highlights?.changed ?? Colors.orange,
              context.l10n.legendChangedValue,
            ),
            if (showDangling)
              _buildLegendItem(
                context,
                Theme.of(context).colorScheme.error,
                context.l10n.legendDanglingValue,
              ),
          ],
        ),
      ),
    );
  }
}
