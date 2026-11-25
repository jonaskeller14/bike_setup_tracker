import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/l10n/l10n.dart';
import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/person.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/pages/forms/setup_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/repositories/component_catalog_repository.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/utils/component_catalog_application.dart';
import 'package:bike_setup_tracker/utils/component_catalog_parser.dart';
import 'package:bike_setup_tracker/utils/component_preset_resolver.dart';
import 'package:bike_setup_tracker/widgets/setup_guide_card.dart';
import 'package:bike_setup_tracker/widgets/setup_page_tab_person.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../goldens/support/localized_test_app.dart';

class _MockSubscriptionService extends Mock implements SubscriptionService {}

const _catalog = '''
brand: Acme
component_type: fork
guides:
  acme:
    label: Acme owner's manual (2027)
    source: https://example.com/acme
    rules:
      - target: pressure
        unit: psi
        input: rider_weight
        input_unit: kg
        rows: { 70-80: 70, 80-90: 80, 90-100: 90 }
      - { target: lsc, value: 4 }
nodes:
  - label: Guided
    level: model
    guide: acme
    adjustments:
      - { name: Pressure, type: numerical, unit: psi, min: 0, max: 120 }
      - { name: LSC, type: step, max: 10 }
''';

/// Rebound keyed by rider weight that follows the entered pressure.
const _sprungCatalog = '''
brand: Acme
component_type: fork
guides:
  acme:
    label: Acme owner's manual (2027)
    source: https://example.com/acme
    spring: pressure
    rules:
      - target: pressure
        unit: psi
        input: rider_weight
        input_unit: kg
        rows: { 70-80: 70, 80-90: 80, 90-100: 90 }
      - target: rebound
        input: rider_weight
        input_unit: kg
        rows: { 70-80: 9, 80-90: 7, 90-100: 5 }
nodes:
  - label: Guided
    level: model
    guide: acme
    adjustments:
      - { name: Pressure, type: numerical, unit: psi, min: 0, max: 120 }
      - { name: Rebound, type: step, max: 13 }
''';

/// Spacers keyed by the travel, an option the fork was linked without.
const _travelCatalog = '''
brand: Acme
component_type: fork
guides:
  acme:
    label: Acme owner's manual (2027)
    source: https://example.com/acme
    rules:
      - target: pressure
        unit: psi
        input: rider_weight
        input_unit: kg
        rows: { 70-80: 70, 80-90: 80, 90-100: 90 }
      - target: volume_spacers
        input: travel_mm
        rows: { 150: 3, 160: 2 }
nodes:
  - label: Guided
    level: model
    guide: acme
    adjustments:
      - { name: Pressure, type: numerical, unit: psi, min: 0, max: 120 }
      - { name: Volume Spacers, type: step, max: 6, visualization: stepper }
    options:
      travel_mm: [150, 160]
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => Directory.systemTemp.path,
    );
  });

  Future<_Harness> open(
    WidgetTester tester, {
    bool enabled = true,
    bool forkHasValues = false,
    bool weightRecorded = true,
    bool weightAttribute = true,
    bool enablePerson = true,
    DateTime? forkInstalledAt,
    bool preloadCatalog = true,
    DateTime? openedAt,
    String catalog = _catalog,
  }) async {
    final harness = (await tester.runAsync(
      () => _Harness.create(
        catalog: catalog,
        enabled: enabled,
        forkHasValues: forkHasValues,
        weightRecorded: weightRecorded,
        weightAttribute: weightAttribute,
        enablePerson: enablePerson,
        forkInstalledAt: forkInstalledAt,
        preloadCatalog: preloadCatalog,
      ),
    ))!;
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.wrap(SetupPage.add(initialDateTimeLocal: openedAt)));
    // The catalog resolves asynchronously.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);
    // The location lookup fails without a platform plugin and its snackbar covers the tabs.
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
    await _settle(tester);
    return harness;
  }

  testWidgets('recommends first values from the last recorded riding weight', (tester) async {
    await open(tester);

    expect(find.byType(SetupGuideCard), findsOneWidget);
    expect(find.text('Recommended values for 82 kg'), findsOneWidget);
    expect(find.text('77 psi'), findsOneWidget);
  });

  testWidgets('loads the guide of a component a new date puts on the bike', (tester) async {
    final now = DateTime.now();
    final target = now.subtract(const Duration(days: 2));
    await open(
      tester,
      forkInstalledAt: now.subtract(const Duration(days: 3)),
      preloadCatalog: false,
      openedAt: now.subtract(const Duration(days: 10)),
    );
    expect(find.byType(SetupGuideCard), findsNothing, reason: 'The fork is not on the bike yet');

    await tester.tap(find.byIcon(Icons.calendar_month));
    await _settle(tester);
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await _settle(tester);
    await tester.enterText(
      find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)),
      '${target.month.toString().padLeft(2, '0')}/${target.day.toString().padLeft(2, '0')}/${target.year}',
    );
    await tester.tap(find.text('OK'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);

    expect(find.byType(SetupGuideCard), findsOneWidget);
  });

  testWidgets('is hidden while the flag is off', (tester) async {
    await open(tester, enabled: false);

    expect(find.byType(SetupGuideCard), findsNothing);
  });

  testWidgets('collapses once the guided component has recorded values', (tester) async {
    await open(tester, forkHasValues: true);

    expect(find.byType(SetupGuideCard), findsOneWidget);
    expect(find.text('77 psi'), findsNothing);

    await tester.tap(find.text('SETUP GUIDE'));
    await _settle(tester);

    expect(find.text('77 psi'), findsOneWidget);
  });

  testWidgets('the adjuster tooltip shows the recommendation once values are recorded', (tester) async {
    await open(tester, forkHasValues: true);

    // The collapsed guide card above pushes the field down.
    await Scrollable.ensureVisible(tester.element(find.text('Pressure', findRichText: true)), alignment: 0.5);
    await _settle(tester);
    await tester.tap(find.text('Pressure', findRichText: true));
    await _settle(tester);

    expect(find.text('Recommended: 77 psi'), findsOneWidget);
    expect(find.text('-7 psi'), findsOneWidget);
  });

  testWidgets('the adjuster tooltip shows no recommendation while the flag is off', (tester) async {
    await open(tester, enabled: false, forkHasValues: true);

    await tester.tap(find.text('Pressure', findRichText: true));
    await _settle(tester);

    expect(find.textContaining('Recommended'), findsNothing);
  });

  testWidgets('follows the riding weight entered on the rider tab', (tester) async {
    await open(tester);

    await _tapTab(tester, Person.iconData);
    await _settle(tester);
    await tester.enterText(
      find.descendant(of: find.byType(SetupPersonTab), matching: find.byType(TextField)),
      '92',
    );
    await _tapTab(tester, Bike.iconData);
    await _settle(tester);

    expect(find.text('Recommended values for 92 kg'), findsOneWidget);
    expect(find.text('87 psi'), findsOneWidget);
  });

  group('weight entered on the card', () {
    Finder cardField() => find.descendant(of: find.byType(SetupGuideCard), matching: find.byType(TextField));

    testWidgets('is saved as the rider\'s value when the rider has the attribute', (tester) async {
      await open(tester, weightRecorded: false);

      expect(find.text("Saved with this setup as Rider's riding weight"), findsOneWidget);
      await tester.enterText(cardField(), '92');
      await _settle(tester);
      expect(find.text('87 psi'), findsOneWidget);

      await _tapTab(tester, Person.iconData);
      await _settle(tester);
      final riderField = tester.widget<TextField>(
        find.descendant(of: find.byType(SetupPersonTab), matching: find.byType(TextField)),
      );
      expect(double.parse(riderField.controller!.text), 92);
    });

    testWidgets('only drives the recommendations while persons are off', (tester) async {
      await open(tester, weightRecorded: false, enablePerson: false);

      expect(find.text('Only used for these recommendations.'), findsOneWidget);
      expect(find.textContaining('Save as', findRichText: true), findsNothing);
      await tester.enterText(cardField(), '92');
      await _settle(tester);
      expect(find.text('87 psi'), findsOneWidget);
    });

    testWidgets('can add the attribute to a rider without one', (tester) async {
      final harness = await open(tester, weightRecorded: false, weightAttribute: false);

      await tester.enterText(cardField(), '92');
      await _settle(tester);
      expect(find.text('87 psi'), findsOneWidget);

      tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
      await _settle(tester);
      // Centered, so the pinned tab bar doesn't cover it.
      final addToRider = find.textContaining("Save as Rider's weight", findRichText: true);
      await Scrollable.ensureVisible(tester.element(addToRider), alignment: 0.5);
      await tester.pump();
      await tester.tap(addToRider);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await _settle(tester);

      final rider = harness.repository.persons[_Harness.personId]!;
      expect(rider.adjustments.single.presetKey, 'person:riding_weight');
      expect(find.text("Saved with this setup as Rider's riding weight"), findsOneWidget);
      expect(find.text('87 psi'), findsOneWidget);
    });
  });

  testWidgets('Apply all fills the fields and leaves a notes line', (tester) async {
    // Tall enough that the notes field and the card are both laid out.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    // The test environment's location error would queue ahead of the confirmation.
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();

    await tester.tap(find.text('Apply all'));
    await _settle(tester);

    final notes = tester.widget<TextField>(find.widgetWithText(TextField, 'Notes (optional)'));
    expect(notes.controller!.text, "Started from recommended values (Acme owner's manual (2027)) · 82 kg");
    expect(find.text('Applied 2 recommended values'), findsOneWidget);
    expect(find.byTooltip('Matches'), findsNWidgets(2));
    expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);
  });

  testWidgets('Apply all can be undone, restoring the values and the notes', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
    Finder notesField() => find.widgetWithText(TextField, 'Notes (optional)');

    await tester.tap(find.text('Apply all'));
    await _settle(tester);
    expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);

    await _undo(tester);
    await _settle(tester);

    expect(find.widgetWithText(TextField, '77.0'), findsNothing);
    expect(find.byTooltip('Not set'), findsNWidgets(2));
    expect(tester.widget<TextField>(notesField()).controller!.text, isEmpty);
  });

  testWidgets('undoing Apply all keeps notes the rider wrote since', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
    Finder notesField() => find.widgetWithText(TextField, 'Notes (optional)');

    await tester.tap(find.text('Apply all'));
    await _settle(tester);
    await tester.enterText(notesField(), 'myNotes');
    await _undo(tester);
    await _settle(tester);

    expect(tester.widget<TextField>(notesField()).controller!.text, 'myNotes');
    expect(find.widgetWithText(TextField, '77.0'), findsNothing);
  });

  testWidgets('tapping a row applies its value and offers to undo it', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();

    await tester.tap(find.descendant(of: find.byType(SetupGuideCard), matching: find.text('Pressure')));
    await _settle(tester);

    expect(find.text('Pressure set to 77 psi'), findsOneWidget);
    expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);
    expect(find.byTooltip('Matches'), findsOneWidget);

    await _undo(tester);
    await _settle(tester);

    expect(find.widgetWithText(TextField, '77.0'), findsNothing);
    expect(find.byTooltip('Not set'), findsNWidgets(2));
  });

  testWidgets('a row waiting for the travel asks for it and saves it to the fork', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final harness = await open(tester, catalog: _travelCatalog);
    Component fork() => harness.repository.components.values.single;
    final card = find.byType(SetupGuideCard);

    expect(find.descendant(of: card, matching: find.text("Needs the component's travel Choose")), findsOneWidget);
    await tester.tap(find.descendant(of: card, matching: find.text('Volume Spacers')));
    await _settle(tester);
    final sheet = find.byType(BottomSheet);
    expect(find.descendant(of: sheet, matching: find.text('Missing catalog details')), findsOneWidget);
    await tester.tap(find.descendant(of: sheet, matching: find.text('160 mm')));
    await tester.pump();
    await tester.tap(find.descendant(of: sheet, matching: find.text('Save')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);

    expect(fork().preset?['travel_mm'], 160);
    expect(fork().adjustments.whereType<SagAdjustment>().single.referenceTravelMm, 160);
    expect(find.text('Acme Guided: Travel 160 mm saved'), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('160 mm')), findsOneWidget);
    expect(find.textContaining("Needs the component's travel"), findsNothing);

    await _undo(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);

    expect(fork().preset?['travel_mm'], isNull);
    expect(fork().adjustments.whereType<SagAdjustment>().single.referenceTravelMm, isNull);
    expect(find.descendant(of: card, matching: find.text("Needs the component's travel Choose")), findsOneWidget);
  });

  testWidgets('undoing a row restores the value it replaced', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, forkHasValues: true);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
    await tester.tap(find.text('SETUP GUIDE'));
    await _settle(tester);

    await tester.tap(find.descendant(of: find.byType(SetupGuideCard), matching: find.text('Pressure')));
    await _settle(tester);
    expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);

    await _undo(tester);
    await _settle(tester);

    expect(find.widgetWithText(TextField, '70.0'), findsOneWidget);
    expect(find.widgetWithText(TextField, '77.0'), findsNothing);
  });

  group('tapping an applied row again', () {
    Finder pressureRow() => find.descendant(of: find.byType(SetupGuideCard), matching: find.text('Pressure'));

    Future<void> openExpanded(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, forkHasValues: true);
      tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
      await tester.tap(find.text('SETUP GUIDE'));
      await _settle(tester);
    }

    testWidgets('restores the value it replaced and hides the applied snackbar', (tester) async {
      await openExpanded(tester);
      await tester.tap(pressureRow());
      await _settle(tester);
      expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);
      expect(find.text('Pressure set to 77 psi'), findsOneWidget);

      await tester.tap(pressureRow());
      await _settle(tester);
      expect(find.widgetWithText(TextField, '70.0'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('also undoes a value set by Apply all', (tester) async {
      await openExpanded(tester);
      await tester.tap(find.text('Apply all'));
      await _settle(tester);
      expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);

      await tester.tap(pressureRow());
      await _settle(tester);
      expect(find.widgetWithText(TextField, '70.0'), findsOneWidget);
    });

    testWidgets('applies the guide again once the rider changed the value', (tester) async {
      await openExpanded(tester);
      await tester.tap(pressureRow());
      await _settle(tester);
      await tester.enterText(find.widgetWithText(TextField, '77.0'), '80');
      await _settle(tester);

      await tester.tap(pressureRow());
      await _settle(tester);
      expect(find.text('Pressure set to 77 psi'), findsOneWidget);
      expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);
      expect(find.widgetWithText(TextField, '70.0'), findsNothing);
    });

    testWidgets('does nothing once the rider changed the value back by hand', (tester) async {
      await openExpanded(tester);
      await tester.tap(pressureRow());
      await _settle(tester);
      await tester.enterText(find.widgetWithText(TextField, '77.0'), '80');
      await _settle(tester);
      await tester.enterText(find.widgetWithText(TextField, '80'), '77');
      await _settle(tester);
      tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
      await _settle(tester);

      await tester.tap(pressureRow());
      await _settle(tester);
      expect(find.widgetWithText(TextField, '77'), findsOneWidget);
      expect(find.widgetWithText(TextField, '70.0'), findsNothing);
    });

    testWidgets('leaves a field cleared before the apply empty', (tester) async {
      await openExpanded(tester);
      await tester.tap(pressureRow());
      await _settle(tester);
      await tester.enterText(find.widgetWithText(TextField, '77.0'), '');
      await _settle(tester);
      await tester.tap(pressureRow());
      await _settle(tester);
      expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);

      await tester.tap(pressureRow());
      await _settle(tester);
      // Not the previous setup's 70 psi, which the setup would not save.
      expect(find.widgetWithText(TextField, '70.0'), findsNothing);
      expect(find.widgetWithText(TextField, '77.0'), findsNothing);
      expect(find.byTooltip('Not set'), findsNWidgets(2));
    });

    testWidgets('the snackbar undo leaves a field cleared before the apply empty', (tester) async {
      await openExpanded(tester);
      await tester.tap(pressureRow());
      await _settle(tester);
      await tester.enterText(find.widgetWithText(TextField, '77.0'), '');
      await _settle(tester);
      await tester.tap(pressureRow());
      await _settle(tester);

      await _undo(tester);
      await _settle(tester);
      expect(find.widgetWithText(TextField, '70.0'), findsNothing);
      expect(find.byTooltip('Not set'), findsNWidgets(2));
    });
  });

  group('a new date with a different previous setup', () {
    Future<void> pickToday(WidgetTester tester) async {
      final today = DateTime.now();
      await tester.tap(find.byIcon(Icons.calendar_month));
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await _settle(tester);
      await tester.enterText(
        find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)),
        '${today.month.toString().padLeft(2, '0')}/${today.day.toString().padLeft(2, '0')}/${today.year}',
      );
      await tester.tap(find.text('OK'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await _settle(tester);
    }

    Future<void> openBeforeTheSetup(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, forkHasValues: true, openedAt: DateTime.now().subtract(const Duration(days: 10)));
      expect(find.widgetWithText(TextField, '70.0'), findsNothing, reason: 'No setup precedes the opening date');
      await pickToday(tester);
      expect(find.text('Yes'), findsOneWidget, reason: 'Asks whether to reset to the new previous values');
    }

    testWidgets('shows the reset values in the fields', (tester) async {
      await openBeforeTheSetup(tester);

      await tester.tap(find.text('Yes'));
      await _settle(tester);

      expect(find.widgetWithText(TextField, '70.0'), findsOneWidget);
    });

    testWidgets('keeps the fields as they were when not reset', (tester) async {
      await openBeforeTheSetup(tester);

      await tester.tap(find.text('No'));
      await _settle(tester);

      // The previous value would show without being saved.
      expect(find.widgetWithText(TextField, '70.0'), findsNothing);
    });
  });

  testWidgets('after Apply all, the rebound follows an edited pressure', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, catalog: _sprungCatalog);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();

    await tester.tap(find.text('Apply all'));
    await _settle(tester);
    // 82 kg: 77 psi and 8 clicks, both from the weight.
    expect(find.byTooltip('Matches'), findsNWidgets(2));
    expect(find.widgetWithText(TextField, '77.0'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '77.0'), '85');
    await _settle(tester);

    // 85 psi is what the guide gives 90 kg, whose rebound is 6.
    expect(find.text('85 psi (≈ 90 kg) · follows your pressure · interpolated'), findsOneWidget);
    expect(find.byTooltip('Matches'), findsNothing);

    await tester.tap(find.text('SETUP GUIDE'));
    await _settle(tester);
    await tester.tap(find.text('Rebound', findRichText: true));
    await _settle(tester);
    expect(find.text('Recommended: 6'), findsOneWidget);
  });
}

/// The snackbar sits below the page's test viewport, out of reach of a tap.
Future<void> _undo(WidgetTester tester) async {
  expect(find.text('UNDO'), findsOneWidget);
  tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed();
  await _settle(tester);
}

/// [SetupPage.add] fetches the location on open, leaving the location chip
/// spinning for the whole test, so the page never settles.
/// The page is taller than the test screen, so scroll the tab into view first.
Future<void> _tapTab(WidgetTester tester, IconData icon) async {
  final tab = find.descendant(of: find.byType(TabBar), matching: find.byIcon(icon));
  await tester.ensureVisible(tab);
  await tester.pump();
  await tester.tap(tab);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

class _Harness {
  static const bikeId = 'bike';
  static const personId = 'person';
  static const weightId = 'weight';

  final AppDatabase database;
  final AppRepository repository;
  final AppSettings settings;
  final ComponentCatalogRepository catalog;

  _Harness({required this.database, required this.repository, required this.settings, required this.catalog});

  static Future<_Harness> create({
    required String catalog,
    required bool enabled,
    required bool forkHasValues,
    required bool weightRecorded,
    required bool weightAttribute,
    required bool enablePerson,
    required DateTime? forkInstalledAt,
    required bool preloadCatalog,
  }) async {
    final brand = parseCatalogFile(catalog);
    final application = buildCatalogApplication(catalogProducts(brand).single, englishL10n);
    final fork = Component(
      name: application.name,
      componentType: application.componentType,
      adjustments: application.adjustments,
      preset: application.preset,
      installations: [
        forkInstalledAt == null
            ? Installation.sinceBeginning(parent: bikeId)
            : Installation(parent: bikeId, dateTimeUTC: forkInstalledAt.toUtc(), dateTimeLocal: forkInstalledAt),
      ],
    );

    final database = AppDatabase.memory();
    final seedRepository = AppRepository(database);
    await seedRepository.addPersons([
      Person(
        id: personId,
        name: 'Rider',
        adjustments: [
          if (weightAttribute)
            NumericalAdjustment(
              id: weightId,
              name: 'Riding weight',
              notes: null,
              unit: AdjustmentUnit.fromLegacy('kg'),
              min: 0,
              presetKey: 'person:riding_weight',
            ),
        ],
      ),
    ]);
    await seedRepository.addBikes([Bike(id: bikeId, name: 'Test Bike', person: personId)]);
    await seedRepository.addComponents([fork]);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await seedRepository.addSetups([
      Setup(
        datetime: yesterday.toUtc(),
        datetimeLocal: yesterday,
        tags: const {},
        bike: bikeId,
        person: personId,
        bikeAdjustmentValues: {if (forkHasValues) fork.adjustments.first.id: const NumericalValue(70)},
        personAdjustmentValues: {if (weightRecorded && weightAttribute) weightId: const NumericalValue(82)},
      ),
    ]);
    seedRepository.dispose();

    final repository = AppRepository(database);
    for (var attempt = 0; attempt < 100 && repository.setups.isEmpty; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final settings = AppSettings()
      ..showOnboarding = false
      ..enablePerson = enablePerson
      ..enableComponentPresets = enabled
      ..enableSetupGuides = enabled;
    return _Harness(
      database: database,
      repository: repository,
      settings: settings,
      catalog: preloadCatalog
          ? ComponentCatalogRepository.withCatalogs([brand])
          : ComponentCatalogRepository.withLoader((type) async => [if (type == brand.componentType) brand]),
    );
  }

  Widget wrap(Widget home) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: repository),
        ChangeNotifierProvider<SubscriptionService>.value(value: _MockSubscriptionService()),
        Provider.value(value: catalog),
      ],
      child: localizedTestApp(theme: materialAppTheme, home: home),
    );
  }

  Future<void> dispose() async {
    // Closing the database right after dispose() races its fire-and-forget
    // subscription cancellation and can hang; wait for cancellation first.
    await repository.disposeAndAwaitCancellation();
    settings.dispose();
    await database.close();
  }
}
