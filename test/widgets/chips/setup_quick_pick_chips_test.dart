import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/utils/setup_quick_pick.dart';
import 'package:bike_setup_tracker/widgets/chips/setup_quick_pick_chips.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/support/localized_test_app.dart';

void main() {
  Future<List<SetupQuickPick>> pumpChips(
    WidgetTester tester, {
    required SetupQuickPick selected,
    bool showBookmarked = true,
  }) async {
    final picked = <SetupQuickPick>[];
    await tester.pumpWidget(
      localizedTestApp(
        theme: materialAppTheme,
        home: Scaffold(
          body: SetupQuickPickChips(selected: selected, showBookmarked: showBookmarked, onSelected: picked.add),
        ),
      ),
    );
    return picked;
  }

  bool isSelected(WidgetTester tester, String label) =>
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;

  testWidgets('offers Last 3, Last 10 and Bookmarked, with the selection marked', (tester) async {
    await pumpChips(tester, selected: SetupQuickPick.last10);

    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(isSelected(tester, 'Last 3'), isFalse);
    expect(isSelected(tester, 'Last 10'), isTrue);
    expect(isSelected(tester, 'Bookmarked'), isFalse);
    expect(find.text('Custom'), findsNothing);
  });

  testWidgets('shows Custom only while it is the selection', (tester) async {
    await pumpChips(tester, selected: SetupQuickPick.custom);

    expect(isSelected(tester, 'Custom'), isTrue);
  });

  testWidgets('hides Bookmarked unless asked, but keeps it while selected', (tester) async {
    await pumpChips(tester, selected: SetupQuickPick.last3, showBookmarked: false);
    expect(find.text('Bookmarked'), findsNothing);

    await pumpChips(tester, selected: SetupQuickPick.bookmarked, showBookmarked: false);
    expect(isSelected(tester, 'Bookmarked'), isTrue);
  });

  testWidgets('reports the tapped pick', (tester) async {
    final picked = await pumpChips(tester, selected: SetupQuickPick.last3);

    await tester.tap(find.text('Last 10'));
    await tester.tap(find.text('Bookmarked'));

    expect(picked, [SetupQuickPick.last10, SetupQuickPick.bookmarked]);
  });

  testWidgets('scrolls instead of overflowing on a narrow screen in German', (tester) async {
    tester.view
      ..physicalSize = const Size(240, 200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      localizedTestApp(
        theme: materialAppTheme,
        locale: const Locale('de'),
        home: Scaffold(
          body: SetupQuickPickChips(selected: SetupQuickPick.custom, showBookmarked: true, onSelected: (_) {}),
        ),
      ),
    );

    expect(find.text('Eigene Auswahl'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
