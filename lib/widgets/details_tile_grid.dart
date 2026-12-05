import 'package:flutter/material.dart';

/// A tile on a bike or component overview that opens a deeper page (open
/// tasks, components, analysis, timeline, history). [DetailsTileGrid] lays
/// them out two per row.
class DetailsTile extends StatelessWidget {
  static const double _padding = 12;

  /// The outline of `Card.outlined` on each side.
  static const double _border = 1;

  final Widget icon;
  final String title;
  final String? subtitle;
  final WidgetBuilder pageBuilder;
  final String? automationId;

  const DetailsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.pageBuilder,
    this.automationId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      identifier: automationId,
      child: Card.outlined(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: pageBuilder)),
          child: Padding(
            padding: const EdgeInsets.all(_padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                icon,
                _TileTitle(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                if (subtitle case final subtitle?)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The width a tile title has in the grid, measured by [DetailsTileGrid]
/// outside its rows' `IntrinsicHeight` (where a `LayoutBuilder` can't run).
class _TitleWidth extends InheritedWidget {
  final double width;

  const _TitleWidth({required this.width, required super.child});

  @override
  bool updateShouldNotify(_TitleWidth oldWidget) => width != oldWidget.width;
}

/// Wraps onto two lines between words, and shrinks only when a single word is
/// wider than the tile (long German compounds at 320 px), so no word is split.
class _TileTitle extends StatelessWidget {
  final String title;
  final TextStyle? style;

  const _TileTitle(this.title, {required this.style});

  @override
  Widget build(BuildContext context) {
    final maxWidth = context.dependOnInheritedWidgetOfExactType<_TitleWidth>()?.width;
    final fontSize = style?.fontSize;
    var fitted = style;
    if (maxWidth != null && fontSize != null) {
      var widest = 0.0;
      for (final word in title.split(' ')) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
          maxLines: 1,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      if (widest > maxWidth) fitted = style!.copyWith(fontSize: fontSize * maxWidth / widest);
    }
    return Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: fitted);
  }
}

/// Two tiles per row, each row as tall as its tallest tile. An odd last tile
/// keeps its half width, so every tile sits in the same column grid.
class DetailsTileGrid extends StatelessWidget {
  static const double spacing = 8;

  final List<Widget> tiles;

  const DetailsTileGrid({super.key, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => _TitleWidth(
        width: (constraints.maxWidth - spacing) / 2 - 2 * (DetailsTile._padding + DetailsTile._border),
        child: Column(
          spacing: spacing,
          children: [
            for (var i = 0; i < tiles.length; i += 2)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing,
                  children: [
                    Expanded(child: tiles[i]),
                    Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
