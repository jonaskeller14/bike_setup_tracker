import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import '../l10n/l10n.dart';
import '../theme.dart';

class InitialChangedValueLegend extends StatelessWidget {
  @Preview(name: "InitialChangedValueLegend")
  const InitialChangedValueLegend({super.key, this.showDangling = false});

  final bool showDangling;

  /// The legend as lines of a section's info tooltip, which has no room
  /// for widgets.
  static InlineSpan tooltipSpan(BuildContext context, {bool showDangling = false}) {
    final highlights = Theme.of(context).extension<ValueHighlightColors>();
    final items = [
      (highlights?.initial ?? Colors.green, context.l10n.legendInitialValue),
      (highlights?.changed ?? Colors.orange, context.l10n.legendChangedValue),
      if (showDangling) (Theme.of(context).colorScheme.error, context.l10n.legendDanglingValue),
    ];
    return TextSpan(
      children: [
        for (final (i, (color, text)) in items.indexed) ...[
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
