import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/pages/details/component_details_page.dart';
import 'package:bike_setup_tracker/pages/details/installation_timeline_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/setup_activity_analysis_service.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/installation_timeline_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';

import '../../goldens/support/localized_test_app.dart';

class MockSubscriptionService extends Mock implements SubscriptionService {
  @override
  bool get hasStravaEntitlement => false;
}

void main() {
  late AppDatabase database;
  late AppRepository appRepository;
  late AppSettings appSettings;
  late SetupActivityAnalysisService setupActivityAnalysisService;
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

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

  Widget createWidgetUnderTest(String bikeId) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appSettings),
        ChangeNotifierProvider.value(value: appRepository),
        ChangeNotifierProvider.value(value: setupActivityAnalysisService),
        ChangeNotifierProvider<SubscriptionService>.value(value: MockSubscriptionService()),
      ],
      child: localizedTestApp(
        theme: materialAppTheme,
        home: InstallationTimelinePage(bikeId: bikeId),
      ),
    );
  }

  Installation onBike(int day) => BikeInstallation(
    bikeId: 'bike1',
    dateTimeUTC: DateTime.utc(2026, 1, day),
    dateTimeLocal: DateTime(2026, 1, day),
  );

  Installation removed(int day) => Uninstallation(
    dateTimeUTC: DateTime.utc(2026, 1, day),
    dateTimeLocal: DateTime(2026, 1, day),
  );

  /// One fork per day, so the table has more rows than fit on the screen, and
  /// enough other types to need horizontal scrolling.
  Future<void> seedManySwaps() async {
    await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
    await appRepository.addComponents([
      Component(
        id: 'frame',
        name: 'Frame V2',
        componentType: ComponentType.frame,
        installations: [onBike(1)],
      ),
      for (var day = 1; day <= 20; day++)
        Component(
          id: 'fork$day',
          name: 'Fork $day',
          componentType: ComponentType.fork,
          installations: [onBike(day), removed(day + 1)],
        ),
      for (final type in [
        ComponentType.shock,
        ComponentType.cockpit,
        ComponentType.stem,
        ComponentType.headset,
        ComponentType.crank,
        ComponentType.chain,
        ComponentType.saddle,
      ])
        Component(id: type.name, name: type.name, componentType: type, installations: [onBike(1)]),
    ]);
  }

  /// Seeds the database, then rebuilds the repository so it loads the rows into
  /// its caches, and pumps the page once the bike has arrived.
  Future<void> pumpPage(WidgetTester tester, {String bikeId = 'bike1', Future<void> Function()? writes}) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      await writes?.call();
      await Future<void>.delayed(Duration.zero);
    });

    appRepository.dispose();
    appRepository = AppRepository(database);

    await tester.pumpWidget(createWidgetUnderTest(bikeId));
    await tester.runAsync(() async {
      for (var attempts = 0; appRepository.bikes['bike1'] == null && attempts < 10; attempts++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    await tester.pumpAndSettle();
  }

  group('InstallationTimelinePage', () {
    testWidgets('shows the title, the bike name and the table', (tester) async {
      await pumpPage(tester, writes: seedManySwaps);

      expect(find.text('Installation Timeline'), findsOneWidget);
      expect(find.text('Test Bike'), findsOneWidget);
      expect(find.byType(InstallationTimelineTable), findsOneWidget);
      expect(find.byType(TableView), findsOneWidget);
      expect(find.text('All Component Types'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the header row visible after a vertical scroll', (tester) async {
      await pumpPage(tester, writes: seedManySwaps);
      expect(find.text('Fork 1'), findsOneWidget);

      await tester.drag(find.byType(TableView), const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(find.text('Fork 1'), findsNothing, reason: 'the first rows scrolled out of view');
      expect(find.text('Fork'), findsOneWidget);
      expect(find.text('Timeline'), findsOneWidget);
    });

    testWidgets('keeps the date column visible after a horizontal scroll', (tester) async {
      await pumpPage(tester, writes: seedManySwaps);
      final date = DateFormat(appSettings.dateFormat).format(DateTime(2026, 1, 2));
      expect(find.text('Frame V2'), findsOneWidget);
      expect(find.text(date), findsOneWidget);

      await tester.drag(find.byType(TableView), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(find.text('Frame V2'), findsNothing, reason: 'the first columns scrolled out of view');
      expect(find.text(date), findsOneWidget);
    });

    testWidgets('shows the table info from the app bar', (tester) async {
      await pumpPage(tester, writes: seedManySwaps);

      await tester.tap(find.byIcon(Icons.info_outline_rounded));
      await tester.pump();

      expect(find.textContaining('Visualizes component setup history'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('a block opens the component details', (tester) async {
      await pumpPage(tester, writes: seedManySwaps);

      await tester.tap(find.text('Frame V2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Component details'));
      await tester.pumpAndSettle();

      expect(find.byType(ComponentDetailsPage), findsOneWidget);
    });

    testWidgets('shows the not-found state for an unknown bike', (tester) async {
      await pumpPage(tester, bikeId: 'missing');

      expect(find.text('Bike not found'), findsOneWidget);
      expect(find.byType(InstallationTimelineTable), findsNothing);
    });
  });
}
