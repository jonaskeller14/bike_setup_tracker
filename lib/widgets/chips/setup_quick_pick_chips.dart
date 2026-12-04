import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../utils/setup_quick_pick.dart';

/// Single-select chips above the setup table that choose which setups the
/// chart shows. Custom only appears while it is the selection, since it is
/// reached by ticking rows, not by tapping a chip.
class SetupQuickPickChips extends StatelessWidget {
  final SetupQuickPick selected;
  final bool showBookmarked;
  final ValueChanged<SetupQuickPick> onSelected;

  const SetupQuickPickChips({
    super.key,
    required this.selected,
    required this.showBookmarked,
    required this.onSelected,
  });

  String _label(BuildContext context, SetupQuickPick pick) => switch (pick) {
    SetupQuickPick.last3 || SetupQuickPick.last10 => context.l10n.setupQuickPickLast(pick.count!),
    SetupQuickPick.bookmarked => context.l10n.setupQuickPickBookmarked,
    SetupQuickPick.custom => context.l10n.setupQuickPickCustom,
  };

  bool _visible(SetupQuickPick pick) => switch (pick) {
    SetupQuickPick.last3 || SetupQuickPick.last10 => true,
    SetupQuickPick.bookmarked => showBookmarked || selected == pick,
    SetupQuickPick.custom => selected == pick,
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 6,
        children: [
          for (final pick in SetupQuickPick.values.where(_visible))
            ChoiceChip(
              showCheckmark: false,
              label: Text(_label(context, pick)),
              selected: pick == selected,
              onSelected: (_) => onSelected(pick),
            ),
        ],
      ),
    );
  }
}
