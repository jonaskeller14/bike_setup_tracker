import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../utils/setup_quick_pick.dart';

class SetupQuickPickChip extends StatelessWidget {
  final SetupQuickPick selected;
  final bool hasSelection;
  final bool offerAll;
  final bool offerBookmarked;
  final ValueChanged<SetupQuickPick> onSelected;

  const SetupQuickPickChip({
    super.key,
    required this.selected,
    required this.hasSelection,
    required this.offerAll,
    required this.offerBookmarked,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FilterChip(
      showCheckmark: false,
      selected: hasSelection,
      label: Text(switch (selected) {
        _ when !hasSelection => l10n.setupQuickPickNone,
        SetupQuickPick.last3 || SetupQuickPick.last10 => l10n.setupQuickPickLast(selected.count!),
        SetupQuickPick.all => l10n.setupQuickPickAll,
        SetupQuickPick.bookmarked => l10n.setupQuickPickBookmarked,
        SetupQuickPick.custom => l10n.setupQuickPickCustom,
      }),
      onSelected: (_) {
        unawaited(HapticFeedback.selectionClick());
        onSelected(nextQuickPick(selected, offerAll: offerAll, offerBookmarked: offerBookmarked));
      },
    );
  }
}
