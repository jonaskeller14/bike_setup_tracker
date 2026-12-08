import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/filters/setup_filter.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/models/setup_history.dart';
import 'package:bike_setup_tracker/models/strava/strava_activity.dart';
import 'package:bike_setup_tracker/pages/details/component_analysis_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/setup_activity_analysis_service.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/utils/automation_ids.dart';
import 'package:bike_setup_tracker/widgets/chips/setup_quick_pick_chip.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_chart_switcher.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_line_chart.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_radial_chart.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_table.dart';
import 'package:bike_setup_tracker/widgets/sheets/analysis_info_sheet.dart';
import 'package:drift/drift.dart' show Value;
import 'package:fl_chart/fl_chart.dart' show LineBarSpot, LineChart, RadarChart;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../goldens/support/localized_test_app.dart';

class MockSubscriptionService extends Mock implements SubscriptionService {
  @override
  bool get hasStravaEntitlement => false;
}

class MockSetupActivityAnalysisService extends Mock implements SetupActivityAnalysisService {}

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
    // The chart sits above the table: a tall view keeps the table on screen.
    TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
  });

  tearDown(() async {
    TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(pathProviderChannel, null);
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
        home: Scaffold(
          body: ComponentAnalysisPage(
            componentId: componentId,
          ),
        ),
      ),
    );
  }

  Widget createTableWidget(int setupCount) {
    final setups = List.generate(
      setupCount,
      (index) => Setup(
        id: 'setup-$index',
        name: 'Setup $index',
        datetime: DateTime(2024, 1, 1).toUtc(),
        datetimeLocal: DateTime(2024, 1, 1),
        tags: const {},
        bike: 'bike1',
        person: null,
        bikeAdjustmentValues: const {},
        personAdjustmentValues: const {},
      ),
    );

    return ChangeNotifierProvider.value(
      value: appSettings,
      child: localizedTestApp(
        theme: materialAppTheme,
        home: Scaffold(
          body: SetupTable(
            key: ValueKey(setupCount),
            activeColumns: const [],
            setups: setups,
            selectedSetupIds: const {},
            sortAscending: true,
            sortColumn: null,
            bikes: const {},
            setupHistory: SetupHistory.empty,
            setupActivityCounts: const {},
            valueFor: (_, _) => null,
            columnLabel: (_) => '',
            onSort: (_, _) {},
            onColumnRemoved: (_) {},
            onSelectAll: (_) {},
            onSetupSelected: (_, _) {},
          ),
        ),
      ),
    );
  }

  Future<void> insertActivity(
    int id,
    DateTime start, {
    Duration elapsed = const Duration(minutes: 10),
    String? gearId = 'gear',
  }) async {
    await database
        .into(database.stravaActivities)
        .insert(
          StravaActivitiesCompanion.insert(
            id: Value(id),
            lastModified: start,
            name: 'Activity $id',
            athlete: 1,
            sportType: SportType.Ride,
            startDate: start,
            startDateLocal: start,
            gearId: Value(gearId),
            movingTime: elapsed.inSeconds,
            elapsedTime: elapsed.inSeconds,
          ),
        );
  }

  Future<void> waitForSetupCount(String setupId, int expectedCount) async {
    for (var attempts = 0; attempts < 20; attempts++) {
      final counts = await setupActivityAnalysisService.getSetupActivityCounts();
      if (counts[setupId] == expectedCount &&
          setupActivityAnalysisService.setupActivityCounts[setupId] == expectedCount) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('Setup $setupId did not reach activity count $expectedCount');
  }

  Future<void> useStaticAnalysisCounts() async {
    final counts = Map<String, int>.unmodifiable(
      await database.stravaDao.getSetupActivityCounts(),
    );
    setupActivityAnalysisService.dispose();
    final service = MockSetupActivityAnalysisService();
    when(() => service.hasAnyActivity).thenReturn(true);
    when(() => service.setupActivityCounts).thenReturn(counts);
    when(() => service.setupActivityCountsLoaded).thenReturn(true);
    when(() => service.setupActivityCountsFailed).thenReturn(false);
    when(service.getSetupActivityCounts).thenAnswer((_) async => counts);
    setupActivityAnalysisService = service;
  }

  Future<void> showChart(WidgetTester tester, String segment) async {
    await tester.tap(find.descendant(of: find.byType(SegmentedButton<SetupChartType>), matching: find.text(segment)));
    await tester.pumpAndSettle();
  }

  Future<void> showActivitiesColumn(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilterChip, 'Columns'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Activities'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
  }

  testWidgets('uses setup-aware rows-per-page options and defaults', (WidgetTester tester) async {
    final cases = <int, List<int>>{
      0: [1],
      3: [3],
      5: [5],
      7: [5, 7],
      10: [5, 10],
      11: [5, 10, 11],
      20: [5, 10, 20],
      21: [5, 10, 20, 21],
      50: [5, 10, 20, 50],
      51: [5, 10, 20, 50],
    };

    for (final entry in cases.entries) {
      await tester.pumpWidget(createTableWidget(entry.key));
      await tester.pumpAndSettle();

      final dropdown = tester.widget<DropdownButton<int>>(find.byType(DropdownButton<int>));
      expect(dropdown.value, entry.key < 5 ? entry.key.clamp(1, 5) : 5);
      expect(dropdown.items!.map((item) => item.value).toList(), entry.value);
    }
  });

  testWidgets('show placeholder when setups are empty', (WidgetTester tester) async {
    final component = Component(
      id: 'comp1',
      name: 'Test Fork',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.fork,
      adjustments: [
        StepAdjustment(
          id: 'adj1',
          name: 'Rebound',
          notes: '',
          unit: AdjustmentUnit.fromLegacy('clicks'),
          min: 0,
          max: 10,
          step: 1,
          visualization: StepAdjustmentVisualization.slider,
        ),
      ],
    );
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([component]);
    });

    appRepository.dispose();
    appRepository = AppRepository(database);
    
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    // Wait for the asynchronous loading of components from the database
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });

    await tester.pumpAndSettle();

    expect(find.text('No setups yet'), findsOneWidget);
    expect(find.text("Record a setup with this component's settings to see its history here."), findsOneWidget);
    expect(find.byType(SetupTable), findsNothing);
  });

  testWidgets('tells filtered-out setups apart from none and clears the filters', (WidgetTester tester) async {
    await seedRepository(tester, () async {
      await appRepository.addBikes([
        Bike(id: 'bike1', name: 'Test Bike', person: null),
        Bike(id: 'bike2', name: 'Other Bike', person: null),
      ]);
      await appRepository.addComponents([
        Component(
          id: 'comp1',
          name: 'Test Fork',
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.fork,
          adjustments: [NumericalAdjustment(id: 'adj1', name: 'Rebound', notes: null, unit: null)],
        ),
      ]);
      await appRepository.addSetups([
        Setup(
          name: 'Setup 1',
          datetime: DateTime.now().toUtc(),
          datetimeLocal: DateTime.now(),
          tags: const {},
          bike: 'bike1',
          person: null,
          bikeAdjustmentValues: const {'adj1': NumericalValue(5)},
          personAdjustmentValues: const {},
        ),
      ]);
    });

    appRepository.dispose();
    appRepository = AppRepository(database);

    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    appRepository.filters.toggleBike('bike2');
    await tester.pumpAndSettle();

    expect(find.text('Nothing matches this filter'), findsOneWidget);
    expect(find.text('No setups yet'), findsNothing);
    expect(find.byType(SetupTable), findsNothing);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();

    expect(find.byType(SetupTable), findsOneWidget);
  });

  testWidgets('show placeholder when component has no adjustments', (WidgetTester tester) async {
    final component = Component(
      id: 'comp1',
      name: 'Test Fork',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.fork,
      adjustments: const [],
    );
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([component]);
    });

    appRepository.dispose();
    appRepository = AppRepository(database);
    
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });

    await tester.pumpAndSettle();

    expect(find.text('No adjustments yet'), findsOneWidget);
    expect(
      find.text('Add the settings you change, like rebound or pressure, to track them across setups.'),
      findsOneWidget,
    );
    expect(find.byType(SetupTable), findsNothing);
  });

  testWidgets('show placeholder when no columns are selected', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: AdjustmentUnit.fromLegacy('clicks'), min: 0, max: 10, step: 1, visualization: StepAdjustmentVisualization.slider);
    final component = Component(
      id: 'comp1',
      name: 'Test Fork',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.fork,
      adjustments: [adjustment],
    );
    await seedRepository(tester, () async {
      await appRepository.addComponents([component]);

      final setup = Setup(
        name: 'Setup 1',
        datetime: DateTime.now().toUtc(),
        datetimeLocal: DateTime.now(),
        tags: const {},
        bike: 'bike1',
        person: null,
        bikeAdjustmentValues: const {'adj1': StepValue(5)},
        personAdjustmentValues: const {},
      );
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addSetups([setup]);
    });
    
    appRepository.dispose();
    appRepository = AppRepository(database);
    
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    // Wait for data
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Open columns sheet
    await tester.tap(find.text('Columns'));
    await tester.pumpAndSettle();

    // Deselect active columns: Name, Date, adj1 (Rebound)
    // Use descendant of Wrap to avoid matching the ones in the DataTable background
    await tester.tap(find.descendant(of: find.byType(Wrap), matching: find.text('Name')));
    await tester.pumpAndSettle();
    
    await tester.tap(find.descendant(of: find.byType(Wrap), matching: find.text('Date')));
    await tester.pumpAndSettle();
    
    await tester.tap(find.descendant(of: find.byType(Wrap), matching: find.text('Rebound')));
    await tester.pumpAndSettle();

    // Tap outside to close the sheet (at the top area which should be the backdrop)
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('Select a column to display the table'), findsOneWidget);

    await tester.tap(find.text('Reset columns'));
    await tester.pumpAndSettle();

    expect(find.byType(SetupTable), findsOneWidget);
  });

  testWidgets('sorting setups by name', (WidgetTester tester) async {
    // Component needs an adjustment for setups with that adjustment to be shown
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: AdjustmentUnit.fromLegacy('clicks'), min: 0, max: 10, step: 1, visualization: StepAdjustmentVisualization.slider);
    final component = Component(
      id: 'comp1',
      name: 'Test Fork',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.fork,
      adjustments: [adjustment],
    );
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([component]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'A Setup', datetime: DateTime(2023).toUtc(), datetimeLocal: DateTime(2023), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'B Setup', datetime: DateTime(2024).toUtc(), datetimeLocal: DateTime(2024), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5)}, personAdjustmentValues: const {}),
      ]);
    });
    
    appRepository.dispose();
    appRepository = AppRepository(database);
    
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    // Wait for data
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Sort by name
    final nameColumn = find.text('Name');
    await tester.tap(nameColumn);
    await tester.pumpAndSettle();

    Iterable<String> getSetupTextOrder() {
      // Find all Text widgets and get their data, filter for our setup names
      final texts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').toList();
      return texts.where((t) => t == 'A Setup' || t == 'B Setup');
    }

    var texts = getSetupTextOrder().toList();
    if (texts.isEmpty) {
        fail("No setups found in table. Check filters.");
    }

    // Ensure we start with A, B or toggle to it
    if (texts.first != 'A Setup') {
      await tester.tap(nameColumn);
      await tester.pumpAndSettle();
      texts = getSetupTextOrder().toList();
    }
    expect(texts, ['A Setup', 'B Setup']);

    // Tap again to reverse
    await tester.tap(nameColumn);
    await tester.pumpAndSettle();
    texts = getSetupTextOrder().toList();
    expect(texts, ['B Setup', 'A Setup']);
  });

  testWidgets('highlights values of setups before the component was installed as dangling', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, min: 0, max: 10, step: 1, visualization: StepAdjustmentVisualization.slider);
    final component = Component(
      id: 'comp1',
      name: 'Test Fork',
      installations: [Installation(parent: 'bike1', dateTimeUTC: DateTime.utc(2024), dateTimeLocal: DateTime(2024))],
      componentType: ComponentType.fork,
      adjustments: [adjustment],
    );
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([component]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Before', datetime: DateTime(2023).toUtc(), datetimeLocal: DateTime(2023), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'After', datetime: DateTime(2025).toUtc(), datetimeLocal: DateTime(2025), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(7)}, personAdjustmentValues: const {}),
      ]);
    });

    appRepository.dispose();
    appRepository = AppRepository(database);

    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    final errorColor = materialAppTheme.colorScheme.error;
    Color? cellColor(String text) =>
        tester.widget<Text>(find.descendant(of: find.byType(SetupTable), matching: find.text(text))).style?.color;

    expect(cellColor('3'), errorColor);
    expect(cellColor('7'), isNot(errorColor));
    await tester.tap(find.byTooltip('Learn more'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AnalysisInfoSheet), matching: find.textContaining('Dangling Value')),
      findsOneWidget,
    );
  });

  testWidgets('the info sheet opens on the selected chart and explains the table', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      for (var attempts = 0; appRepository.setups['s1'] == null && attempts < 10; attempts++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: find.byType(AppBar), matching: find.byIcon(ComponentType.fork.getIconData())),
      findsOneWidget,
    );
    expect(find.text('ADJUSTMENT HISTORY'), findsNothing);

    await showChart(tester, 'Radial');
    await tester.tap(find.byTooltip('Learn more'));
    await tester.pumpAndSettle();

    final sheet = find.byType(AnalysisInfoSheet);
    final page = find.descendant(of: find.byType(PageView), matching: find.text('Radial Chart'));
    expect(tester.getRect(page).left, greaterThanOrEqualTo(0), reason: 'the radial page is the one in view');
    expect(tester.getRect(page).right, lessThanOrEqualTo(tester.view.physicalSize.width / tester.view.devicePixelRatio));
    expect(find.descendant(of: sheet, matching: find.text('Adjustment History Table')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('Changed Value')), findsOneWidget);
  });

  testWidgets('sortColumn and remove columns so that index >= length', (WidgetTester tester) async {
    final adjustment1 = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    final adjustment2 = StepAdjustment(id: 'adj2', name: 'Compression', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    
    final component = Component(
      id: 'comp1',
      name: 'Test Fork',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.fork,
      adjustments: [adjustment1, adjustment2],
    );
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([component]);
      await appRepository.addSetups([Setup(name: 'Setup 1', datetime: DateTime.now().toUtc(), datetimeLocal: DateTime.now(), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5), 'adj2': StepValue(5)}, personAdjustmentValues: const {})]);
    });
    
    appRepository.dispose();
    appRepository = AppRepository(database);
    
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    // Wait for data
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Sort by Compression
    await tester.tap(find.text('Compression'));
    await tester.pumpAndSettle();

    // Remove Compression directly from its table header.
    await tester.longPress(
      find.descendant(of: find.byType(DataTable), matching: find.text('Compression')),
    );
    await tester.pumpAndSettle();

    // It should not crash, and the column should be removed from the DataTable
    // We check that it's not found in the DataTable (descendant of DataTable)
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Compression')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('follows component edits (removed column, new name)', (WidgetTester tester) async {
    final adjustmentOld = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    
    final component = Component(
      id: 'comp1',
      name: 'Old Fork Name',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.fork,
      adjustments: [adjustmentOld],
    );
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([component]);
      await appRepository.addSetups([Setup(name: 'Setup 1', datetime: DateTime.now().toUtc(), datetimeLocal: DateTime.now(), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5)}, personAdjustmentValues: const {})]);
    });
    
    appRepository.dispose();
    appRepository = AppRepository(database);
    
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    // Wait for data
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Initial assertions
    expect(find.text('Old Fork Name'), findsOneWidget);
    expect(find.text('Rebound'), findsOneWidget);
    expect(find.text('New Volume Spacers'), findsNothing);

    await tester.runAsync(
      () => appRepository.editComponents([
        component.copyWith(
          name: 'New Fork Name',
          adjustments: [
            StepAdjustment(id: 'adj2', name: 'New Volume Spacers', notes: '', unit: null, step: 1, min: 0, max: 5, visualization: StepAdjustmentVisualization.slider),
          ],
        ),
      ]),
    );
    await tester.runAsync(() async {
      for (var attempts = 0; appRepository.components['comp1']?.name != 'New Fork Name' && attempts < 20; attempts++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();

    // Assertions after edit
    expect(find.text('New Fork Name'), findsOneWidget);
    expect(find.text('Rebound'), findsNothing);
    expect(find.text('No setups yet'), findsOneWidget);
    expect(find.byType(SetupTable), findsNothing);
  });

  // ── Setup activity counts ─────────────────────────────────────────────────

  testWidgets('offers the Activities column when data exists and clears its sort when removed', (
    WidgetTester tester,
  ) async {
    final adjustment = StepAdjustment(
      id: 'adj1',
      name: 'Rebound',
      notes: '',
      unit: null,
      step: 1,
      min: 0,
      max: 10,
      visualization: StepAdjustmentVisualization.slider,
    );
    final setupTime = DateTime.utc(2024, 1, 1);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null, stravaGear: 'gear')]);
      await appRepository.addComponents([Component(
        id: 'comp1',
        name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([Setup(
        id: 's1',
        name: 'Setup 1',
        datetime: setupTime,
        datetimeLocal: setupTime,
        tags: const {},
        bike: 'bike1',
        person: null,
        bikeAdjustmentValues: const {'adj1': StepValue(5)},
        personAdjustmentValues: const {},
      )]);
    });
    // This test writes inside runAsync after the swap. A query stream first
    // listened to under fake async refetches there, parks on drift's lock until
    // the next pump and deadlocks the real-async query queued behind it. The
    // activity-rates stream is keyed by the current second, so it is such a new
    // stream whenever the swap lands in a later second than setUp.
    await tester.runAsync(() async {
      appRepository.dispose();
      appRepository = AppRepository(database);
    });
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);

    Finder activitiesHeader() => find.descendant(
      of: find.byType(DataTable),
      matching: find.text('Activities'),
    );

    expect(activitiesHeader(), findsNothing);

    await tester.runAsync(() async {
      await insertActivity(1, setupTime.add(const Duration(hours: 1)));
      await waitForSetupCount('s1', 1);
    });
    await tester.pumpAndSettle();

    await showActivitiesColumn(tester);
    expect(activitiesHeader(), findsOneWidget);
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('1')), findsWidgets);

    await tester.tap(activitiesHeader());
    await tester.pumpAndSettle();
    expect(tester.widget<PaginatedDataTable>(find.byType(PaginatedDataTable)).sortColumnIndex, isNotNull);

    await tester.runAsync(() async {
      await database.delete(database.stravaActivities).go();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();

    expect(activitiesHeader(), findsNothing);
    expect(tester.widget<PaginatedDataTable>(find.byType(PaginatedDataTable)).sortColumnIndex, isNull);

    await tester.runAsync(() async {
      await insertActivity(2, setupTime.add(const Duration(hours: 2)));
      await waitForSetupCount('s1', 1);
    });
    await tester.pumpAndSettle();
    expect(activitiesHeader(), findsNothing);
  });

  testWidgets('sorts Activities numerically with missing counts displayed as zero', (
    WidgetTester tester,
  ) async {
    final adjustment = StepAdjustment(
      id: 'adj1',
      name: 'Rebound',
      notes: '',
      unit: null,
      step: 1,
      min: 0,
      max: 10,
      visualization: StepAdjustmentVisualization.slider,
    );
    final baseTime = DateTime.utc(2024, 1, 1);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null, stravaGear: 'gear')]);
      await appRepository.addComponents([Component(
        id: 'comp1',
        name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        for (var index = 0; index < 3; index++)
          Setup(
            id: 's${index + 1}',
            name: 'Setup ${index + 1}',
            datetime: baseTime.add(Duration(days: index)),
            datetimeLocal: baseTime.add(Duration(days: index)),
            tags: const {},
            bike: 'bike1',
            person: null,
            bikeAdjustmentValues: {'adj1': StepValue(index)},
            personAdjustmentValues: const {},
          ),
      ]);
      await insertActivity(1, baseTime.add(const Duration(hours: 1)));
      await insertActivity(2, baseTime.add(const Duration(hours: 2)));
      await insertActivity(3, baseTime.add(const Duration(days: 2, hours: 1)));
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.runAsync(useStaticAnalysisCounts);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);
    await tester.pump(const Duration(milliseconds: 100));
    await showActivitiesColumn(tester);

    final activitiesHeader = find.descendant(
      of: find.byType(DataTable),
      matching: find.text('Activities'),
    );
    await tester.tap(activitiesHeader);
    await tester.pump();

    List<String> setupOrder() => tester
        .widgetList<Text>(find.descendant(of: find.byType(DataTable), matching: find.byType(Text)))
        .map((text) => text.data)
        .whereType<String>()
        .where((text) => text.startsWith('Setup '))
        .toList();

    expect(setupOrder(), ['Setup 2', 'Setup 3', 'Setup 1']);
    expect(tester.widget<Text>(find.byKey(const ValueKey('setup-activity-count-s2'))).data, '0');

    await tester.tap(activitiesHeader);
    await tester.pump();
    expect(setupOrder(), ['Setup 1', 'Setup 3', 'Setup 2']);
  });

  testWidgets('keeps full-timeline counts when a boundary setup is tag-filtered', (
    WidgetTester tester,
  ) async {
    appSettings.enableSetupTags = true;
    final adjustment = StepAdjustment(
      id: 'adj1',
      name: 'Rebound',
      notes: '',
      unit: null,
      step: 1,
      min: 0,
      max: 10,
      visualization: StepAdjustmentVisualization.slider,
    );
    final baseTime = DateTime.utc(2024, 1, 1);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null, stravaGear: 'gear')]);
      await appRepository.addComponents([Component(
        id: 'comp1',
        name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([Setup(
        id: 'visible',
        name: 'Visible Setup',
        datetime: baseTime,
        datetimeLocal: baseTime,
        tags: const {'visible'},
        bike: 'bike1',
        person: null,
        bikeAdjustmentValues: const {'adj1': StepValue(1)},
        personAdjustmentValues: const {},
      )]);
      await appRepository.addSetups([Setup(
        id: 'hidden-boundary',
        name: 'Hidden Boundary',
        datetime: baseTime.add(const Duration(days: 1)),
        datetimeLocal: baseTime.add(const Duration(days: 1)),
        tags: const {'hidden'},
        bike: 'bike1',
        person: null,
        bikeAdjustmentValues: const {'adj1': StepValue(2)},
        personAdjustmentValues: const {},
      )]);
      await insertActivity(1, baseTime.add(const Duration(hours: 1)));
      await insertActivity(2, baseTime.add(const Duration(days: 1, hours: 1)));
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.runAsync(useStaticAnalysisCounts);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);
    await tester.pumpAndSettle();

    expect(setupActivityAnalysisService.setupActivityCounts['visible'], 1);
    expect(find.text('Visible Setup'), findsWidgets);
    expect(find.text('Hidden Boundary'), findsWidgets);
    await showActivitiesColumn(tester);

    appRepository.filters.setup = const SetupFilter(tags: {'visible'});
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Visible Setup')), findsOneWidget);
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Hidden Boundary')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('setup-activity-count-visible'))).data, '1');
  });

  testWidgets('uses complete activity history beyond the repository page', (
    WidgetTester tester,
  ) async {
    final adjustment = StepAdjustment(
      id: 'adj1',
      name: 'Rebound',
      notes: '',
      unit: null,
      step: 1,
      min: 0,
      max: 10,
      visualization: StepAdjustmentVisualization.slider,
    );
    final baseTime = DateTime.utc(2024, 1, 1);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null, stravaGear: 'gear')]);
      await appRepository.addComponents([Component(
        id: 'comp1',
        name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([Setup(
        id: 's1',
        name: 'Setup 1',
        datetime: baseTime,
        datetimeLocal: baseTime,
        tags: const {},
        bike: 'bike1',
        person: null,
        bikeAdjustmentValues: const {'adj1': StepValue(1)},
        personAdjustmentValues: const {},
      )]);
      for (var id = 1; id <= 75; id++) {
        await insertActivity(id, baseTime.add(Duration(minutes: id)));
      }
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.runAsync(useStaticAnalysisCounts);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);
    await tester.runAsync(() async {
      await appRepository.loadMoreStravaActivities();
      var attempts = 0;
      while (appRepository.stravaActivities.length < 50 && attempts < 20) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    expect(appRepository.stravaActivities.length, 50);
    expect(setupActivityAnalysisService.setupActivityCounts['s1'], 75);
    await showActivitiesColumn(tester);
    expect(tester.widget<Text>(find.byKey(const ValueKey('setup-activity-count-s1'))).data, '75');
  });

  // ── Row selection ──────────────────────────────────────────────────────────

  testWidgets('initially selects the 3 most recent setups and labels chart endpoints', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        for (int i = 1; i <= 7; i++)
          Setup(
            id: 's$i', name: 'Setup $i',
            datetime: DateTime(2024, 1, i).toUtc(), datetimeLocal: DateTime(2024, 1, i),
            tags: const {}, bike: 'bike1', person: null,
            bikeAdjustmentValues: {'adj1': StepValue(i)},
            personAdjustmentValues: const {},
          ),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    final lineChart = tester.widget<SetupLineChart>(
      find.byType(SetupLineChart),
    );
    expect(lineChart.selectedSetups.map((setup) => setup.id), ['s7', 's6', 's5']);
    expect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-07')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-05')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-06')),
      findsNothing,
    );
    final chartBounds = tester.getRect(find.byType(SetupLineChart));
    final firstLabelBounds = tester.getRect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-07')),
    );
    final lastLabelBounds = tester.getRect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-05')),
    );
    expect(firstLabelBounds.left, greaterThanOrEqualTo(chartBounds.left));
    expect(lastLabelBounds.right, lessThanOrEqualTo(chartBounds.right));

    await tester.tap(find.descendant(of: find.byType(DataTable), matching: find.text('Name')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-07')),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-05')),
      findsNothing,
    );

    await tester.tap(find.descendant(of: find.byType(DataTable), matching: find.text('Date')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-07')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(SetupLineChart), matching: find.text('2024-01-05')),
      findsOneWidget,
    );

    final rowsPerPageDropdown = tester.widget<DropdownButton<int>>(find.byType(DropdownButton<int>));
    expect(rowsPerPageDropdown.items!.map((item) => item.value), contains(7));
  });

  testWidgets('header checkbox shows and controls selection across all pages', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        for (int i = 1; i <= 6; i++)
          Setup(
            id: 's$i', name: 'Setup $i',
            datetime: DateTime(2024, 1, i).toUtc(), datetimeLocal: DateTime(2024, 1, i),
            tags: const {}, bike: 'bike1', person: null,
            bikeAdjustmentValues: {'adj1': StepValue(i)},
            personAdjustmentValues: const {},
          ),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    Checkbox selectAll() => tester.widget(find.byKey(const ValueKey('select-all-setups')));

    expect(selectAll().value, isNull);

    await tester.tap(find.text('Setup 3'));
    await tester.tap(find.text('Setup 2'));
    await tester.pumpAndSettle();

    // The current page is fully selected, but Setup 1 on page two is not.
    expect(selectAll().value, isNull);

    await tester.tap(find.byKey(const ValueKey('select-all-setups')));
    await tester.pumpAndSettle();
    expect(selectAll().value, isTrue);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byKey(const ValueKey('select-setup-s1'))).value, isTrue);

    await tester.tap(find.byKey(const ValueKey('select-all-setups')));
    await tester.pumpAndSettle();
    expect(selectAll().value, isFalse);
    expect(tester.widget<Checkbox>(find.byKey(const ValueKey('select-setup-s1'))).value, isFalse);
  });

  testWidgets('exposes the automation identifiers the screenshot flows use', (WidgetTester tester) async {
    final semantics = tester.ensureSemantics();
    // The radial chart (and its legend) needs at least three numerical columns.
    final adjustments = [
      for (final name in ['Rebound', 'LSC', 'HSC'])
        StepAdjustment(id: name, name: name, notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
    ];
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: adjustments,
      )]);
      await appRepository.addSetups([
        Setup(
          id: 's1', name: 'Setup 1',
          datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1),
          tags: const {}, bike: 'bike1', person: null,
          bikeAdjustmentValues: const {'Rebound': StepValue(1), 'LSC': StepValue(2), 'HSC': StepValue(3)},
          personAdjustmentValues: const {},
        ),
        // The line chart (and its legend) needs at least two setups.
        Setup(
          id: 's2', name: 'Setup 2',
          datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2),
          tags: const {}, bike: 'bike1', person: null,
          bikeAdjustmentValues: const {'Rebound': StepValue(2), 'LSC': StepValue(2), 'HSC': StepValue(3)},
          personAdjustmentValues: const {},
        ),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    void expectIds(List<String> ids) {
      for (final id in ids) {
        expect(find.bySemanticsIdentifier(id, skipOffstage: false), findsOneWidget, reason: id);
      }
    }

    expectIds([
      AutomationIds.componentDetailsAdjustmentHistory,
      AutomationIds.componentDetailsColumns,
      AutomationIds.setupTableSelectAll,
      AutomationIds.componentDetailsLineChart,
      AutomationIds.lineChartLegend(0),
    ]);
    // One chart at a time: the radial chart's ids appear once it is chosen.
    await showChart(tester, 'Radial');
    expectIds([AutomationIds.componentDetailsRadialChart, AutomationIds.radialChartLegend(0)]);
    semantics.dispose();
  });

  testWidgets('the line chart tooltip lists five values and counts the rest', (WidgetTester tester) async {
    final adjustments = [
      for (var i = 0; i < 7; i++)
        StepAdjustment(id: 'adj$i', name: 'Adjustment $i', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
    ];
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: adjustments,
      )]);
      await appRepository.addSetups([
        for (var day = 1; day <= 2; day++)
          Setup(
            id: 's$day', name: 'Setup $day',
            datetime: DateTime(2024, 1, day).toUtc(), datetimeLocal: DateTime(2024, 1, day),
            tags: const {}, bike: 'bike1', person: null,
            bikeAdjustmentValues: {for (final adjustment in adjustments) adjustment.id: StepValue(day)},
            personAdjustmentValues: const {},
          ),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);

    final data = tester.widget<LineChart>(find.byType(LineChart)).data;
    final spots = [for (final (i, bar) in data.lineBarsData.indexed) LineBarSpot(bar, i, bar.spots.first)];
    expect(spots, hasLength(7));
    final items = data.lineTouchData.touchTooltipData.getTooltipItems(spots);

    expect(items.nonNulls, hasLength(5));
    final lastShown = items[4]!;
    expect(TextSpan(text: lastShown.text, children: lastShown.children).toPlainText(), endsWith('+2 more'));
  });

  testWidgets('tapping a selected row deselects it', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup Old', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup New', datetime: DateTime(2024, 2, 1).toUtc(), datetimeLocal: DateTime(2024, 2, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(7)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Both rows selected: header (true) + 2 rows (true) = 3 true checkboxes
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.value == true), findsNWidgets(3));

    // With 1 StepAdjustment (<3 required for radar), setup names only appear in the
    // DataTable — not in chart legends — so the finder is unambiguous.
    await tester.tap(find.text('Setup Old'));
    await tester.pumpAndSettle();

    // 1 row selected (true), 1 deselected (false); header becomes null (tristate)
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.value == true), findsNWidgets(1));
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.value == false), findsNWidgets(1));
    // Line chart requires at least 2 selected setups
    expect(find.text('Not enough setups'), findsOneWidget);
  });

  testWidgets('tapping an unselected row selects it', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup Old', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup New', datetime: DateTime(2024, 2, 1).toUtc(), datetimeLocal: DateTime(2024, 2, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(7)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Both rows are initially selected: header (true) + 2 rows (true) = 3 true checkboxes
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.value == true), findsNWidgets(3));

    // Deselect one row
    await tester.tap(find.text('Setup Old'));
    await tester.pumpAndSettle();

    // 1 selected (true), 1 deselected (false); header becomes null (tristate)
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.value == false), findsNWidgets(1));

    // Reselect it by tapping its (now unchecked) leading checkbox — the checkbox column
    // is the leftmost column and always on-screen, so this avoids any scroll-position issues.
    await tester.tap(find.byWidgetPredicate((w) => w is Checkbox && w.value == false));
    await tester.pumpAndSettle();

    // Both rows selected again: header (true) + 2 rows (true) = 3 true checkboxes
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.value == true), findsNWidgets(3));
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.value == false), findsNothing);
  });

  testWidgets('reselecting a deselected radar setup does not restore its highlight', (WidgetTester tester) async {
    final adjustments = [
      StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      StepAdjustment(id: 'adj2', name: 'Compression', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      StepAdjustment(id: 'adj3', name: 'Volume Spacers', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
    ];
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: adjustments,
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3), 'adj2': StepValue(4), 'adj3': StepValue(5)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup 2', datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5), 'adj2': StepValue(6), 'adj3': StepValue(7)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);
    await showChart(tester, 'Radial');

    final radarSetup = find.descendant(
      of: find.byType(SetupRadialChart),
      matching: find.text('Setup 1'),
    );
    await tester.ensureVisible(radarSetup);
    await tester.tap(radarSetup);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(radarSetup).style?.fontWeight, FontWeight.bold);

    final setupRow = find.descendant(of: find.byType(DataTable), matching: find.text('Setup 1'));
    await tester.ensureVisible(setupRow);
    await tester.tap(setupRow);
    await tester.pumpAndSettle();
    await tester.tap(setupRow);
    await tester.pumpAndSettle();

    final reselectedRadarSetup = find.descendant(
      of: find.byType(SetupRadialChart),
      matching: find.text('Setup 1'),
    );
    await tester.ensureVisible(reselectedRadarSetup);
    expect(tester.widget<Text>(reselectedRadarSetup).style?.fontWeight, FontWeight.normal);
  });

  testWidgets('radar setups with equal charted values share one line and highlight together', (WidgetTester tester) async {
    final adjustments = [
      StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      StepAdjustment(id: 'adj2', name: 'Compression', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      StepAdjustment(id: 'adj3', name: 'Volume Spacers', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
    ];
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: adjustments,
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3), 'adj2': StepValue(4), 'adj3': StepValue(5)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup 2', datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3), 'adj2': StepValue(4), 'adj3': StepValue(5)}, personAdjustmentValues: const {}),
        Setup(id: 's3', name: 'Setup 3', datetime: DateTime(2024, 1, 3).toUtc(), datetimeLocal: DateTime(2024, 1, 3), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3), 'adj2': StepValue(6), 'adj3': StepValue(7)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);
    await showChart(tester, 'Radial');

    final radarChart = tester.widget<RadarChart>(
      find.descendant(of: find.byType(SetupRadialChart), matching: find.byType(RadarChart)),
    );
    expect(radarChart.data.dataSets, hasLength(2));

    Finder legendEntry(String name) => find.descendant(of: find.byType(SetupRadialChart), matching: find.text(name));
    await tester.ensureVisible(legendEntry('Setup 1'));
    await tester.tap(legendEntry('Setup 1'));
    await tester.pumpAndSettle();

    final setup1 = tester.widget<Text>(legendEntry('Setup 1')).style;
    final setup2 = tester.widget<Text>(legendEntry('Setup 2')).style;
    final setup3 = tester.widget<Text>(legendEntry('Setup 3')).style;
    expect(setup1?.fontWeight, FontWeight.bold);
    expect(setup2?.fontWeight, FontWeight.bold);
    expect(setup3?.fontWeight, FontWeight.normal);
    expect(setup1?.color, isNotNull);
    expect(setup2?.color, setup1?.color);
  });

  testWidgets('the radar highlight survives switching to another chart and back', (WidgetTester tester) async {
    final adjustments = [
      StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      StepAdjustment(id: 'adj2', name: 'Compression', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      StepAdjustment(id: 'adj3', name: 'Volume Spacers', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
    ];
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: adjustments,
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3), 'adj2': StepValue(4), 'adj3': StepValue(5)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup 2', datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5), 'adj2': StepValue(6), 'adj3': StepValue(7)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);
    await showChart(tester, 'Radial');

    Finder legendEntry(String name) => find.descendant(of: find.byType(SetupRadialChart), matching: find.text(name));
    await tester.ensureVisible(legendEntry('Setup 1'));
    await tester.tap(legendEntry('Setup 1'));
    await tester.pumpAndSettle();

    await showChart(tester, 'Line');
    expect(find.byType(SetupRadialChart), findsNothing);
    await showChart(tester, 'Radial');

    await tester.ensureVisible(legendEntry('Setup 1'));
    expect(tester.widget<Text>(legendEntry('Setup 1')).style?.fontWeight, FontWeight.bold);
    expect(tester.widget<Text>(legendEntry('Setup 2')).style?.fontWeight, FontWeight.normal);
  });

  testWidgets('re-enabling a removed line-chart column does not restore its highlight', (WidgetTester tester) async {
    final adjustments = [
      StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      StepAdjustment(id: 'adj2', name: 'Compression', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
    ];
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: adjustments,
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3), 'adj2': StepValue(4)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup 2', datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5), 'adj2': StepValue(6)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await _waitForComponent(tester, appRepository);

    final lineColumn = find.descendant(
      of: find.byType(SetupLineChart),
      matching: find.text('Rebound'),
    );
    await tester.ensureVisible(lineColumn);
    await tester.tap(lineColumn);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(lineColumn).style?.fontWeight, FontWeight.bold);

    await tester.longPress(lineColumn);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Rebound')), findsNothing);

    await tester.ensureVisible(find.text('Columns'));
    await tester.tap(find.text('Columns'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Wrap), matching: find.text('Rebound')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    final reenabledLineColumn = find.descendant(
      of: find.byType(SetupLineChart),
      matching: find.text('Rebound'),
    );
    await tester.ensureVisible(reenabledLineColumn);
    expect(tester.widget<Text>(reenabledLineColumn).style?.fontWeight, FontWeight.normal);
  });

  // ── Chart placeholders ─────────────────────────────────────────────────────

  testWidgets('line and radar charts show placeholder when no numerical columns are active', (WidgetTester tester) async {
    final adjustment = CategoricalAdjustment(id: 'adj1', name: 'Tire Brand', notes: '', unit: null, options: const {'Brand A', 'Brand B'});
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: {'adj1': TextValue.orNull('Brand A')!}, personAdjustmentValues: const {})]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Neither chart can plot categorical values.
    expect(find.text('Select numerical or step adjustment columns to visualize trends'), findsOneWidget);
    await showChart(tester, 'Radial');
    expect(find.text('Select numerical or step adjustment columns to visualize trends'), findsOneWidget);
  });

  testWidgets('line and radar charts show placeholder when no setups are selected', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup 2', datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Deselect both rows; setup names only appear in DataTable (radar shows placeholder)
    await tester.tap(find.text('Setup 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setup 2'));
    await tester.pumpAndSettle();

    expect(find.text('Select setups in the table below to visualize the chart'), findsOneWidget);
    await showChart(tester, 'Radial');
    expect(find.text('Select setups in the table below to visualize the chart'), findsOneWidget);
  });

  testWidgets('line chart shows placeholder when fewer than 2 setups are selected', (WidgetTester tester) async {
    final adjustment = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adjustment],
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup 2', datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(5)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();

    // Deselect one row, leaving only 1 selected
    await tester.tap(find.text('Setup 1'));
    await tester.pumpAndSettle();

    expect(find.text('Not enough setups'), findsOneWidget);
  });

  testWidgets('radar chart shows placeholder when fewer than 3 numerical columns are active', (WidgetTester tester) async {
    // 2 numerical columns < 3 required for a radar chart
    final adj1 = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    final adj2 = StepAdjustment(id: 'adj2', name: 'Compression', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    await seedRepository(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([Component(
        id: 'comp1', name: 'Test Fork',
        installations: [Installation.sinceBeginning(parent: 'bike1')],
        componentType: ComponentType.fork,
        adjustments: [adj1, adj2],
      )]);
      await appRepository.addSetups([
        Setup(id: 's1', name: 'Setup 1', datetime: DateTime(2024, 1, 1).toUtc(), datetimeLocal: DateTime(2024, 1, 1), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(3), 'adj2': StepValue(5)}, personAdjustmentValues: const {}),
        Setup(id: 's2', name: 'Setup 2', datetime: DateTime(2024, 1, 2).toUtc(), datetimeLocal: DateTime(2024, 1, 2), tags: const {}, bike: 'bike1', person: null, bikeAdjustmentValues: const {'adj1': StepValue(4), 'adj2': StepValue(7)}, personAdjustmentValues: const {}),
      ]);
    });
    appRepository.dispose();
    appRepository = AppRepository(database);
    await tester.pumpWidget(createWidgetUnderTest('comp1'));
    await tester.runAsync(() async {
      int attempts = 0;
      while (appRepository.components['comp1'] == null && attempts < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
    });
    await tester.pumpAndSettle();
    await showChart(tester, 'Radial');

    expect(find.text('Not enough columns'), findsOneWidget);
  });

  // ── Quick picks ────────────────────────────────────────────────────────────

  group('quick picks', () {
    final rebound = StepAdjustment(id: 'adj1', name: 'Rebound', notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);

    /// [count] setups on consecutive days, Setup 1 the oldest; [bikeOf] picks each one's bike.
    Future<void> pumpWithSetups(
      WidgetTester tester,
      int count, {
      Set<int> bookmarked = const {},
      String Function(int index) bikeOf = _onBike1,
      List<Adjustment>? adjustments,
    }) async {
      await seedRepository(tester, () async {
        await appRepository.addBikes([
          Bike(id: 'bike1', name: 'Test Bike', person: null),
          Bike(id: 'bike2', name: 'Other Bike', person: null),
        ]);
        await appRepository.addComponents([Component(
          id: 'comp1', name: 'Test Fork',
          installations: [Installation.sinceBeginning(parent: 'bike1')],
          componentType: ComponentType.fork,
          adjustments: adjustments ?? [rebound],
        )]);
        await appRepository.addSetups([
          for (int i = 1; i <= count; i++)
            Setup(
              id: 's$i', name: 'Setup $i',
              datetime: DateTime(2024, 1, i).toUtc(), datetimeLocal: DateTime(2024, 1, i),
              tags: const {}, bike: bikeOf(i), person: null,
              bikeAdjustmentValues: {for (final adjustment in adjustments ?? [rebound]) adjustment.id: StepValue(i % 10)},
              personAdjustmentValues: const {},
              isBookmarked: bookmarked.contains(i),
            ),
        ]);
      });
      appRepository.dispose();
      appRepository = AppRepository(database);
      await tester.pumpWidget(createWidgetUnderTest('comp1'));
      await _waitForComponent(tester, appRepository);
    }

    Iterable<String> chartedIds(WidgetTester tester) =>
        tester.widget<SetupLineChart>(find.byType(SetupLineChart)).selectedSetups.map((setup) => setup.id);
    Finder pickChip(String label) => find.widgetWithText(SetupQuickPickChip, label);
    Future<void> tapPick(WidgetTester tester) async {
      await tester.tap(find.byType(SetupQuickPickChip));
      await tester.pumpAndSettle();
    }
    Future<void> tickRow(WidgetTester tester, String setupId) async {
      await tester.tap(find.byKey(ValueKey('select-setup-$setupId')));
      await tester.pumpAndSettle();
    }

    testWidgets('Last 10 selects the ten newest setups across table pages', (tester) async {
      await pumpWithSetups(tester, 12);
      expect(pickChip('Last 3'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s12', 's11', 's10']));

      await tapPick(tester);

      expect(pickChip('Last 10'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals([for (int i = 3; i <= 12; i++) 's$i']));
      // Only the first table page (5 rows) is on screen, all of them ticked.
      expect(tester.widget<Checkbox>(find.byKey(const ValueKey('select-setup-s8'))).value, isTrue);
    });

    testWidgets('All follows Last 10 when there are more than ten setups', (tester) async {
      await pumpWithSetups(tester, 12);
      await tapPick(tester);
      await tapPick(tester);

      expect(pickChip('All'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals([for (int i = 1; i <= 12; i++) 's$i']));

      await tapPick(tester);
      expect(pickChip('Last 3'), findsOneWidget);
    });

    testWidgets('ticking a row switches to Custom and keeps the other picked setups', (tester) async {
      await pumpWithSetups(tester, 5);
      expect(find.text('Custom'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('select-setup-s1')));
      await tester.pumpAndSettle();

      expect(pickChip('Custom'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s5', 's4', 's3', 's1']));

      // From Custom the chip starts over at Last 3.
      await tapPick(tester);
      expect(pickChip('Last 3'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s5', 's4', 's3']));
    });

    testWidgets('the header checkbox switches to All, which follows the filters', (tester) async {
      // The two newest setups are on another bike.
      await pumpWithSetups(tester, 6, bikeOf: (i) => i > 4 ? 'bike2' : 'bike1');
      appRepository.filters.toggleBike('bike1');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('select-all-setups')));
      await tester.pumpAndSettle();

      expect(pickChip('All'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s1', 's2', 's3', 's4']));

      appRepository.filters.toggleBike('bike1');
      await tester.pumpAndSettle();

      expect(chartedIds(tester), unorderedEquals(['s1', 's2', 's3', 's4', 's5', 's6']));
    });

    testWidgets('ticking the last unticked row switches back to All', (tester) async {
      await pumpWithSetups(tester, 4);
      await tester.tap(find.byKey(const ValueKey('select-all-setups')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('select-setup-s2')));
      await tester.pumpAndSettle();
      expect(pickChip('Custom'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('select-setup-s2')));
      await tester.pumpAndSettle();
      expect(pickChip('All'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s1', 's2', 's3', 's4']));
    });

    testWidgets('unticking every row shows "None selected", and the chip brings Last 3 back', (tester) async {
      await pumpWithSetups(tester, 4);

      // Partly ticked → all ticked → none ticked.
      await tester.tap(find.byKey(const ValueKey('select-all-setups')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('select-all-setups')));
      await tester.pumpAndSettle();

      expect(pickChip('None selected'), findsOneWidget);
      expect(find.text('Custom'), findsNothing);

      await tapPick(tester);
      expect(pickChip('Last 3'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s4', 's3', 's2']));
    });

    testWidgets('Bookmarked needs the bookmark feature and a bookmarked setup', (tester) async {
      appSettings.enableSetupBookmark = false;
      await pumpWithSetups(tester, 5, bookmarked: {1, 2});
      await tapPick(tester);
      await tapPick(tester);
      expect(pickChip('Last 3'), findsOneWidget, reason: 'Bookmarked is skipped without the feature');

      appSettings.enableSetupBookmark = true;
      await tester.pumpAndSettle();
      await tapPick(tester);
      await tapPick(tester);

      expect(pickChip('Bookmarked'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s1', 's2']));
    });

    testWidgets('hides the pick while the histogram is shown', (tester) async {
      await pumpWithSetups(tester, 3);
      expect(find.byType(SetupQuickPickChip), findsOneWidget);

      await showChart(tester, 'Histogram');
      expect(find.byType(SetupQuickPickChip), findsNothing);

      await showChart(tester, 'Line');
      expect(find.byType(SetupQuickPickChip), findsOneWidget);
    });

    testWidgets('re-resolves Last 3 when the filters change', (tester) async {
      // The two newest setups are on another bike.
      await pumpWithSetups(tester, 6, bikeOf: (i) => i > 4 ? 'bike2' : 'bike1');
      expect(chartedIds(tester), unorderedEquals(['s6', 's5', 's4']));

      appRepository.filters.toggleBike('bike1');
      await tester.pumpAndSettle();

      expect(pickChip('Last 3'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s4', 's3', 's2']));
    });

    testWidgets('opens on All with three setups or fewer, where it is the only pick', (tester) async {
      await pumpWithSetups(tester, 3);
      expect(pickChip('All'), findsOneWidget);

      await tapPick(tester);
      expect(pickChip('All'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s1', 's2', 's3']));
    });

    testWidgets('skips Last 10 with ten setups or fewer', (tester) async {
      await pumpWithSetups(tester, 8);
      expect(pickChip('Last 3'), findsOneWidget);

      await tapPick(tester);
      expect(pickChip('All'), findsOneWidget);
      await tapPick(tester);
      expect(pickChip('Last 3'), findsOneWidget);
    });

    testWidgets('a Last 10 that a filter makes redundant becomes All, and stays All', (tester) async {
      // The four newest setups are on another bike.
      await pumpWithSetups(tester, 12, bikeOf: (i) => i > 8 ? 'bike2' : 'bike1');
      await tapPick(tester);
      expect(pickChip('Last 10'), findsOneWidget);

      appRepository.filters.toggleBike('bike1');
      await tester.pumpAndSettle();
      expect(pickChip('All'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals([for (int i = 1; i <= 8; i++) 's$i']));

      appRepository.filters.toggleBike('bike1');
      await tester.pumpAndSettle();
      expect(pickChip('All'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals([for (int i = 1; i <= 12; i++) 's$i']));
    });

    testWidgets('unticking and ticking a row again brings Last 3 and Last 10 back', (tester) async {
      await pumpWithSetups(tester, 12);

      await tickRow(tester, 's12');
      expect(pickChip('Custom'), findsOneWidget);
      await tickRow(tester, 's12');
      expect(pickChip('Last 3'), findsOneWidget);

      await tapPick(tester);
      await tickRow(tester, 's12');
      expect(pickChip('Custom'), findsOneWidget);
      await tickRow(tester, 's12');
      expect(pickChip('Last 10'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals([for (int i = 3; i <= 12; i++) 's$i']));
    });

    testWidgets('ticking an extra row and unticking it brings Bookmarked back', (tester) async {
      appSettings.enableSetupBookmark = true;
      await pumpWithSetups(tester, 12, bookmarked: {1, 2});
      for (var taps = 0; taps < 3; taps++) {
        await tapPick(tester);
      }
      expect(pickChip('Bookmarked'), findsOneWidget);

      await tickRow(tester, 's12');
      expect(pickChip('Custom'), findsOneWidget);
      await tickRow(tester, 's12');
      expect(pickChip('Bookmarked'), findsOneWidget);
      expect(chartedIds(tester), unorderedEquals(['s1', 's2']));
    });

    testWidgets('when two picks select the same setups, the one you came from comes back', (tester) async {
      appSettings.enableSetupBookmark = true;
      // The three newest setups are the bookmarked ones.
      await pumpWithSetups(tester, 5, bookmarked: {3, 4, 5});

      await tickRow(tester, 's5');
      await tickRow(tester, 's5');
      expect(pickChip('Last 3'), findsOneWidget);

      await tapPick(tester);
      await tapPick(tester);
      expect(pickChip('Bookmarked'), findsOneWidget);
      await tickRow(tester, 's5');
      await tickRow(tester, 's5');
      expect(pickChip('Bookmarked'), findsOneWidget);
    });

    testWidgets('ticking exactly the three newest setups by hand reads Last 3', (tester) async {
      await pumpWithSetups(tester, 5);
      // Partly ticked → all ticked → none ticked.
      await tester.tap(find.byKey(const ValueKey('select-all-setups')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('select-all-setups')));
      await tester.pumpAndSettle();
      expect(pickChip('None selected'), findsOneWidget);

      await tickRow(tester, 's5');
      await tickRow(tester, 's4');
      expect(pickChip('Custom'), findsOneWidget);
      await tickRow(tester, 's3');
      expect(pickChip('Last 3'), findsOneWidget);
    });

    testWidgets('a long press on a radial legend entry and ticking it again brings the pick back', (tester) async {
      final adjustments = [
        for (final id in ['adj1', 'adj2', 'adj3'])
          StepAdjustment(id: id, name: id, notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider),
      ];
      await pumpWithSetups(tester, 5, adjustments: adjustments);
      await showChart(tester, 'Radial');
      Iterable<String> radialIds() =>
          tester.widget<SetupRadialChart>(find.byType(SetupRadialChart)).selectedSetups.map((setup) => setup.id);

      final legendEntry = find.descendant(of: find.byType(SetupRadialChart), matching: find.text('Setup 5'));
      await tester.ensureVisible(legendEntry);
      await tester.longPress(legendEntry);
      await tester.pumpAndSettle();
      expect(pickChip('Custom'), findsOneWidget);
      expect(radialIds(), unorderedEquals(['s4', 's3']));

      await tester.ensureVisible(find.byKey(const ValueKey('select-setup-s5')));
      await tickRow(tester, 's5');
      expect(pickChip('Last 3'), findsOneWidget);
      expect(radialIds(), unorderedEquals(['s5', 's4', 's3']));
    });
  });

  group('session state', () {
    StepAdjustment step(String id, String name) =>
        StepAdjustment(id: id, name: name, notes: '', unit: null, step: 1, min: 0, max: 10, visualization: StepAdjustmentVisualization.slider);
    final rebound = step('adj1', 'Rebound');
    final compression = step('adj2', 'Compression');
    final fork = Component(
      id: 'comp1', name: 'Test Fork',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.fork,
      adjustments: [rebound, compression],
    );
    final shock = Component(
      id: 'comp2', name: 'Test Shock',
      installations: [Installation.sinceBeginning(parent: 'bike1')],
      componentType: ComponentType.shock,
      adjustments: [step('adj3', 'Preload')],
    );

    /// [count] setups on consecutive days, Setup 1 the oldest, then the fork's page.
    Future<void> pumpWithSetups(WidgetTester tester, int count) async {
      await seedRepository(tester, () async {
        await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
        await appRepository.addComponents([fork, shock]);
        await appRepository.addSetups([
          for (int i = 1; i <= count; i++)
            Setup(
              id: 's$i', name: 'Setup $i',
              datetime: DateTime(2024, 1, i).toUtc(), datetimeLocal: DateTime(2024, 1, i),
              tags: const {}, bike: 'bike1', person: null,
              bikeAdjustmentValues: {'adj1': StepValue(i % 10), 'adj2': StepValue((i + 3) % 10), 'adj3': StepValue(i % 5)},
              personAdjustmentValues: const {},
            ),
        ]);
      });
      appRepository.dispose();
      appRepository = AppRepository(database);
      await tester.pumpWidget(createWidgetUnderTest('comp1'));
      await _waitForComponent(tester, appRepository);
    }

    /// Leaves the page and opens [componentId]'s page again, with the same repository.
    Future<void> reopen(WidgetTester tester, [String componentId = 'comp1']) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(createWidgetUnderTest(componentId));
      await tester.pumpAndSettle();
    }

    SetupTable table(WidgetTester tester) => tester.widget<SetupTable>(find.byType(SetupTable));
    Finder pickChip(String label) => find.widgetWithText(SetupQuickPickChip, label);
    Finder columnHeader(String label) => find.descendant(of: find.byType(SetupTable), matching: find.text(label));

    testWidgets('reopening restores columns, sort, chart and pick', (tester) async {
      await pumpWithSetups(tester, 12);
      await tester.tap(find.byType(SetupQuickPickChip));
      await tester.pumpAndSettle();
      await tester.tap(columnHeader('Rebound'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Columns'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Compression'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      await showChart(tester, 'Radial');
      final sortColumn = table(tester).sortColumn;
      expect(sortColumn, isNotNull);

      await reopen(tester);

      expect(find.byType(SetupRadialChart), findsOneWidget);
      expect(pickChip('Last 10'), findsOneWidget);
      expect(table(tester).sortColumn, sortColumn);
      expect(columnHeader('Rebound'), findsOneWidget);
      expect(columnHeader('Compression'), findsNothing);
    });

    testWidgets('another component starts with the defaults', (tester) async {
      await pumpWithSetups(tester, 12);
      await tester.tap(find.byType(SetupQuickPickChip));
      await tester.pumpAndSettle();
      await showChart(tester, 'Radial');

      await reopen(tester, 'comp2');

      expect(find.byType(SetupLineChart), findsOneWidget);
      expect(pickChip('Last 3'), findsOneWidget);
      expect(table(tester).sortColumn, isNull);
    });

    testWidgets('a column removed between visits is dropped, and its sort with it', (tester) async {
      await pumpWithSetups(tester, 5);
      await tester.tap(columnHeader('Rebound'));
      await tester.pumpAndSettle();
      expect(table(tester).sortColumn, isNotNull);
      await tester.pumpWidget(const SizedBox());

      await tester.runAsync(() => appRepository.editComponents([fork.copyWith(adjustments: [compression])]));
      await tester.runAsync(() async {
        for (var attempts = 0; appRepository.components['comp1']!.adjustments.length != 1 && attempts < 20; attempts++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await reopen(tester);

      expect(tester.takeException(), isNull);
      expect(columnHeader('Rebound'), findsNothing);
      expect(columnHeader('Compression'), findsOneWidget);
      expect(table(tester).sortColumn, isNull);
    });

    testWidgets('a custom selection keeps its other setups when one is deleted between visits', (tester) async {
      await pumpWithSetups(tester, 5);
      await tester.tap(find.byKey(const ValueKey('select-setup-s1')));
      await tester.pumpAndSettle();
      expect(pickChip('Custom'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await tester.runAsync(() => appRepository.removeSetups([appRepository.setups['s3']!]));
      await tester.runAsync(() async {
        for (var attempts = 0; appRepository.setups.containsKey('s3') && attempts < 20; attempts++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await reopen(tester);

      expect(pickChip('Custom'), findsOneWidget);
      expect(table(tester).selectedSetupIds, unorderedEquals(['s5', 's4', 's1']));
    });
  });
}

String _onBike1(int index) => 'bike1';

Future<void> _waitForComponent(WidgetTester tester, AppRepository appRepository) async {
  await tester.runAsync(() async {
    int attempts = 0;
    while (appRepository.components['comp1'] == null && attempts < 10) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      attempts++;
    }
  });
  await tester.pumpAndSettle();
}
