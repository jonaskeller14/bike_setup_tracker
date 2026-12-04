import 'package:flutter/material.dart';

import 'info_tooltip.dart';
import 'tooltip_style.dart';

/// The section titles' info tooltip, as an app bar action. An optional
/// [title] heads the text, e.g. to name the chart it describes.
class AppBarInfoAction extends StatelessWidget {
  final String? title;
  final String info;

  const AppBarInfoAction({super.key, this.title, required this.info});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = TooltipStyle.inverse(context);
    final textStyle = theme.textTheme.bodyMedium?.copyWith(color: style.foreground);
    return infoTooltip(
      context: context,
      style: style,
      triggerMode: TooltipTriggerMode.tap,
      margin: const EdgeInsets.symmetric(horizontal: 24),
      message: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (title case final title?) Text(title, style: textStyle?.copyWith(fontWeight: FontWeight.bold)),
          Text(info, style: textStyle),
        ],
      ),
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Icon(Icons.info_outline_rounded),
      ),
    );
  }
}
