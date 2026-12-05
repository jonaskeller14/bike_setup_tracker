import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/utils/setup_quick_pick.dart';
import 'package:bike_setup_tracker/widgets/chips/setup_quick_pick_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/support/localized_test_app.dart';

void main() {
  Future<List<SetupQuickPick>> pumpChip(
    WidgetTester tester, {
    required SetupQuickPick selected,
    bool hasSelection = true,
    bool offerAll = false,
    bool offerBookmarked = true,
    Locale locale = const Locale('en'),
  }) async {
    final picked = <SetupQuickPick>[];
    await tester.pumpWidget(
      localizedTestApp(
        theme: materialAppTheme,
        locale: locale,
        home: Scaffold(
          body: SetupQuickPickChip(
            selected: selected,
            hasSelection: hasSelection,
            offerAll: offerAll,
            offerBookmarked: offerBookmarked,
            onSelected: picked.add,
          ),
        ),
      ),
    );
    return picked;
  }

  testWidgets('names the current pick, without an icon', (tester) async {
    await pumpChip(tester, selected: SetupQuickPick.last10);

    expect(find.text('Last 10'), findsOneWidget);
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).avatar, isNull);

    await pumpChip(tester, selected: SetupQuickPick.all);
    expect(find.text('All'), findsOneWidget);

    await pumpChip(tester, selected: SetupQuickPick.custom);
    expect(find.text('Custom'), findsOneWidget);
  });

  testWidgets('a tap reports the next pick', (tester) async {
    final picked = await pumpChip(tester, selected: SetupQuickPick.last10);
    await tester.tap(find.byType(FilterChip));
    expect(picked, [SetupQuickPick.bookmarked]);
  });

  testWidgets('a tap moves on to All when it is offered', (tester) async {
    final picked = await pumpChip(tester, selected: SetupQuickPick.last10, offerAll: true);
    await tester.tap(find.byType(FilterChip));
    expect(picked, [SetupQuickPick.all]);
  });

  testWidgets('skips Bookmarked when it is not offered', (tester) async {
    final picked = await pumpChip(tester, selected: SetupQuickPick.last10, offerBookmarked: false);
    await tester.tap(find.byType(FilterChip));
    expect(picked, [SetupQuickPick.last3]);
  });

  testWidgets('an empty selection reads "None selected", unselected, and a tap brings Last 3 back', (tester) async {
    for (final pick in [SetupQuickPick.custom, SetupQuickPick.bookmarked]) {
      final picked = await pumpChip(tester, selected: pick, hasSelection: false);

      expect(find.text('None selected'), findsOneWidget, reason: '$pick');
      expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isFalse, reason: '$pick');
      await tester.tap(find.byType(FilterChip));
      expect(picked, [SetupQuickPick.last3], reason: '$pick');
    }
  });

  testWidgets('fits the longest German label on a narrow screen', (tester) async {
    tester.view
      ..physicalSize = const Size(240, 200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpChip(tester, selected: SetupQuickPick.custom, locale: const Locale('de'));

    expect(find.text('Eigene Auswahl'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
