import 'package:flutter/material.dart';

/// An app bar title with a smaller line below it, e.g. a page name above the
/// bike or component it belongs to.
class AppBarSubtitleTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const AppBarSubtitleTitle({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
