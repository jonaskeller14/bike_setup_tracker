import 'package:flutter/material.dart';

/// An app bar title with a smaller line below it, e.g. a page name above the
/// bike or component it belongs to, optionally led by [subtitleIcon].
class AppBarSubtitleTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData? subtitleIcon;

  const AppBarSubtitleTitle({super.key, required this.title, required this.subtitle, this.subtitleIcon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final subtitleText = Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: subtitleStyle);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (subtitleIcon case final icon?)
          Row(
            spacing: 4,
            children: [
              Icon(icon, size: 14, color: subtitleStyle?.color),
              Flexible(child: subtitleText),
            ],
          )
        else
          subtitleText,
      ],
    );
  }
}
