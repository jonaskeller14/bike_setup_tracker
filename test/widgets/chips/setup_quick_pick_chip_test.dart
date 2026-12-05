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
    List<SetupQuickPick> offered = SetupQuickPick.values,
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
            offered: offered.where((pick) => pick != SetupQuickPick.custom).toList(),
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

  testWidgets('a tap reports the next offered pick', (tester) async {
    var picked = await pumpChip(tester, selected: SetupQuickPick.last10);
    await tester.tap(find.byType(FilterChip));
    expect(picked, [SetupQuickPick.all]);

    picked = await pumpChip(tester, selected: SetupQuickPick.last3, offered: const [SetupQuickPick.last3, SetupQuickPick.all]);
    await tester.tap(find.byType(FilterChip));
    expect(picked, [SetupQuickPick.all]);
  });

  testWidgets('a tap keeps All when it is the only pick', (tester) async {
    final picked = await pumpChip(tester, selected: SetupQuickPick.all, offered: const [SetupQuickPick.all]);
    await tester.tap(find.byType(FilterChip));
    expect(picked, [SetupQuickPick.all]);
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
