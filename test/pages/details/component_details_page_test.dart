import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/pages/details/bike_details_page.dart';
import 'package:bike_setup_tracker/pages/details/component_analysis_page.dart';
import 'package:bike_setup_tracker/pages/details/component_details_page.dart';
import 'package:bike_setup_tracker/pages/details/component_history_page.dart';
import 'package:bike_setup_tracker/pages/details/mounted_components_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/setup_activity_analysis_service.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/utils/automation_ids.dart';
import 'package:bike_setup_tracker/widgets/details_tile_grid.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_table.dart';
import 'package:bike_setup_tracker/widgets/display_installation_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../goldens/support/localized_test_app.dart';

class MockSubscriptionService extends Mock implements SubscriptionService {
  @override
  bool get hasStravaEntitlement => false;
}

/// Runs [writes] against the repository and waits for drift to deliver them.
///
/// A batched insert runs inside a single transaction, and drift dispatches its
/// table updates only once that transaction unwinds. Yielding one event loop
/// turn lets the query streams refetch first; otherwise the pending refetch is
/// dropped along with the old subscription when the repository is replaced, and
/// the seeded rows never reach its caches.
Future<void> seedRepository(WidgetTester tester, Future<void> Function() writes) {
  return tester.runAsync(() async {
    await writes();
    await Future<void>.delayed(Duration.zero);
  });
}

void main() {
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late AppDatabase database;
  late AppRepository appRepository;
  late AppSettings appSettings;
  late SetupActivityAnalysisService setupActivityAnalysisService;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      (call) async => Directory.systemTemp.path,
    );
    SharedPreferences.setMockInitialValues({});
    database = AppDatabase.memory();
    appRepository = AppRepository(database);
    appSettings = AppSettings();
    setupActivityAnalysisService = SetupActivityAnalysisService(database);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      null,
    );
    // Closing the database right after dispose() races its fire-and-forget
    // subscription cancellation and can hang; wait for cancellation first.
    await appRepository.disposeAndAwaitCancellation();
    appSettings.dispose();
    setupActivityAnalysisService.dispose();
    await database.close();
  });

  Widget createWidgetUnderTest(String componentId) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appSettings),
        ChangeNotifierProvider.value(value: appRepository),
        ChangeNotifierProvider.value(value: setupActivityAnalysisService),
        ChangeNotifierProvider<SubscriptionService>.value(value: MockSubscriptionService()),
      ],
      child: localizedTestApp(
        theme: materialAppTheme,
        home: ComponentDetailsPage(componentId: componentId),
      ),
    );
  }

  /// Seeds the database, then rebuilds the repository so it loads the rows into
  /// its caches, and pumps the page once the component has arrived.
  Future<void> pumpPageWith(WidgetTester tester, Future<void> Function() writes) async {
    await seedRepository(tester, writes);
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      for (var attempts = 0; appRepository.components['comp1'] == null && attempts < 10; attempts++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    await tester.pumpAndSettle();
  }

  final rebound = StepAdjustment(
    id: 'adj1',
    name: 'Rebound',
    notes: '',
    unit: null,
    step: 1,
    min: 0,
    max: 10,
    visualization: StepAdjustmentVisualization.slider,
  );

  Setup setup(String id, int day, Map<String, AdjustmentValue> values) => Setup(
    id: id,
    name: 'Setup $id',
    datetime: DateTime(2024, 1, day).toUtc(),
    datetimeLocal: DateTime(2024, 1, day),
    tags: const {},
    bike: 'bike1',
    person: null,
    bikeAdjustmentValues: values,
    personAdjustmentValues: const {},
  );

  testWidgets('shows installation history for complex data when feature is disabled', (WidgetTester tester) async {
    appSettings.enableInstallationTimeline = false;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'comp1',
          name: 'Test Fork',
          installations: [
            Installation.sinceBeginning(parent: 'bike1'),
            Uninstallation(
              dateTimeUTC: DateTime.utc(2026, 1, 2),
              dateTimeLocal: DateTime(2026, 1, 2),
            ),
          ],
          componentType: ComponentType.fork,
        ),
      ]);
    });

    expect(find.byType(DisplayInstallationTimeline), findsNothing);
    final date = DateFormat(appSettings.dateFormat, 'en').format(DateTime(2026, 1, 2));
    expect(find.descendant(of: find.widgetWithText(DetailsTile, 'History'), matching: find.text('Last: $date')), findsOneWidget);
    await tester.tap(find.widgetWithText(DetailsTile, 'History'));
    await tester.pumpAndSettle();
    expect(find.byType(ComponentHistoryPage), findsOneWidget);
    expect(find.byType(DisplayInstallationTimeline), findsOneWidget);
  });

  testWidgets('the History tile says "From beginning" when there is only the initial installation', (
    WidgetTester tester,
  ) async {
    appSettings.enableInstallationTimeline = true;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'comp1',
          name: 'Test Fork',
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.fork,
        ),
      ]);
    });

    final tile = find.widgetWithText(DetailsTile, 'History');
    expect(find.descendant(of: tile, matching: find.text('From beginning')), findsOneWidget);
  });

  testWidgets('counts the setups with its values on the Analysis tile, without a date or table', (
    WidgetTester tester,
  ) async {
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'comp1',
          name: 'Test Fork',
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.fork,
          adjustments: [rebound],
        ),
      ]);
      await appRepository.addSetups([
        setup('s1', 1, const {'adj1': StepValue(3)}),
        setup('s2', 2, const {'adj1': StepValue(5)}),
        // No value of this component: not counted.
        setup('s3', 3, const {}),
      ]);
    });

    final tile = find.widgetWithText(DetailsTile, 'Analysis');
    expect(tile, findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('2 setups')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.textContaining('2024')), findsNothing);
    expect(find.byType(SetupTable), findsNothing);
  });

  testWidgets('the Analysis tile opens the analysis page, and Back returns', (WidgetTester tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'comp1',
          name: 'Test Fork',
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.fork,
          adjustments: [rebound],
        ),
      ]);
      await appRepository.addSetups([
        setup('s1', 1, const {'adj1': StepValue(3)}),
      ]);
    });

    final tile = find.bySemanticsIdentifier(AutomationIds.componentDetailsAnalysis);
    expect(tile, findsOneWidget);
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byType(ComponentAnalysisPage), findsOneWidget);
    expect(find.byType(SetupTable), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ComponentAnalysisPage), findsNothing);
    expect(find.byType(ComponentDetailsPage), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('does not overflow with a long name on a narrow screen', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'comp1',
          name: 'Extraordinarily Long Suspension Fork Name ' * 3,
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.fork,
          adjustments: [rebound],
        ),
      ]);
    });

    expect(find.widgetWithText(DetailsTile, 'Analysis'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows where it is mounted, and the bike row opens that bike', (WidgetTester tester) async {
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'wheel',
          name: 'Test Wheel',
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.wheelFront,
        ),
        Component(
          id: 'comp1',
          name: 'Test Tire',
          installations: [Installation.componentSinceBeginning(parentComponentId: 'wheel')],
          componentType: ComponentType.tire,
        ),
      ]);
    });
    expect(find.widgetWithText(ListTile, 'Test Wheel'), findsOneWidget);
    final bikeRow = find.widgetWithText(ListTile, 'Test Bike');
    expect(bikeRow, findsOneWidget);

    await tester.tap(bikeRow);
    await tester.pumpAndSettle();
    expect(find.byType(BikeDetailsPage), findsOneWidget);
  });

  testWidgets('says when it is not installed', (WidgetTester tester) async {
    await pumpPageWith(tester, () async {
      await appRepository.addComponents([
        Component(id: 'comp1', name: 'Spare Fork', installations: const [], componentType: ComponentType.fork),
      ]);
    });
    final row = find.widgetWithText(ListTile, 'Not installed');
    expect(row, findsOneWidget);
    expect(tester.widget<ListTile>(row).onTap, isNull);
  });

  testWidgets('shows the Subcomponents tile only with the flag on, and it opens the list', (
    WidgetTester tester,
  ) async {
    appSettings.enableInstallOnComponent = false;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'comp1',
          name: 'Test Wheel',
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.wheelFront,
        ),
        Component(
          id: 'tire',
          name: 'Test Tire',
          installations: [Installation.componentSinceBeginning(parentComponentId: 'comp1')],
          componentType: ComponentType.tire,
        ),
      ]);
    });
    final tile = find.widgetWithText(DetailsTile, 'Subcomponents');
    expect(tile, findsNothing);

    appSettings.enableInstallOnComponent = true;
    await tester.pumpAndSettle();
    expect(find.descendant(of: tile, matching: find.text('1 installed')), findsOneWidget);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(MountedComponentsPage), findsOneWidget);
    expect(find.text('Test Tire'), findsOneWidget);
  });
}
