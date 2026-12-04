import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../tooltips/info_tooltip.dart';
import '../tooltips/tooltip_style.dart';

class SectionTitle extends StatelessWidget {
  final String title;
  final String? infoText;
  final InlineSpan? legend;
  final Widget? trailing;

  const SectionTitle({super.key, required this.title, this.infoText, this.legend, this.trailing});

  @override
  Widget build(BuildContext context) {
    // Stack instead of a plain Row: placing [trailing] directly in the Row would
    // increase the Row's height whenever the trailing widget is taller than the
    // title text (e.g. an IconButton with its touch target), causing unequal
    // vertical gaps around the dividers that precede each section. By using a
    // Stack, the height is determined solely by the Padding+Row (text only).
    // The trailing is Positioned so it doesn't affect layout height but remains
    // fully tappable. A SizedBox(width: 20) in the Row reserves the horizontal
    // space so the title text never overlaps the trailing widget.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(title.toUpperCase(), style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                  color: Theme.of(context).colorScheme.primary
                )),
              ),
              if (infoText != null || legend != null)
                infoTooltip(
                  context: context,
                  style: TooltipStyle.inverse(context),
                  triggerMode: TooltipTriggerMode.tap,
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  message: _info(context),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.7),
                  ),
                ),
              if (trailing != null) const SizedBox(width: 20),
            ],
          ),
        ),
        if (trailing case final t?)
          Positioned(
            right: 16,
            top: 0,
            bottom: 0,
            child: Center(child: t),
          ),
      ],
    );
  }

  Widget _info(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTextStyle.merge(
      style: theme.textTheme.bodyMedium?.copyWith(color: TooltipStyle.inverse(context).foreground),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (infoText case final infoText?) Text(infoText),
          if (legend case final legend?)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(context.l10n.legendTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text.rich(legend),
              ],
            ),
        ],
      ),
    );
  }
}
