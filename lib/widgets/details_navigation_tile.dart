import 'package:flutter/material.dart';

/// A row on a details page that opens a deeper page, e.g. the analysis or the
/// installation timeline. Styled like the page's expansion tiles.
class DetailsNavigationTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final WidgetBuilder pageBuilder;

  const DetailsNavigationTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.pageBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: pageBuilder)),
    );
  }
}
