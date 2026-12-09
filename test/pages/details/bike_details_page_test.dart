import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/attachment.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/feedback/test_session.dart';
import 'package:bike_setup_tracker/models/person.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/models/task/task_association.dart';
import 'package:bike_setup_tracker/models/task/task_rule.dart';
import 'package:bike_setup_tracker/models/task/task_threshold/task_threshold.dart';
import 'package:bike_setup_tracker/pages/details/bike_analysis_page.dart';
import 'package:bike_setup_tracker/pages/details/bike_details_page.dart';
import 'package:bike_setup_tracker/pages/details/installation_timeline_page.dart';
import 'package:bike_setup_tracker/pages/details/mounted_components_page.dart';
import 'package:bike_setup_tracker/pages/details/open_tasks_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/setup_activity_analysis_service.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/attachment_row.dart';
import 'package:bike_setup_tracker/widgets/details_tile_grid.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_table.dart';
import 'package:bike_setup_tracker/widgets/installation_timeline_table.dart';
import 'package:bike_setup_tracker/widgets/items/component_list_card.dart';
import 'package:bike_setup_tracker/widgets/items/test_session_options_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../goldens/support/localized_test_app.dart';

class MockSubscriptionService extends Mock implements SubscriptionService {
  MockSubscriptionService({this.hasStravaEntitlement = false});

  @override
  final bool hasStravaEntitlement;
}

class MockSetupActivityAnalysisService extends Mock implements SetupActivityAnalysisService {}
const _testSessionsHidden = true;

void main() {
  late AppDatabase database;
  late AppRepository appRepository;
  late AppSettings appSettings;
  late SetupActivityAnalysisService setupActivityAnalysisService;
  late bool hasStravaEntitlement;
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
    hasStravaEntitlement = false;
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(pathProviderChannel, null);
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
        ChangeNotifierProvider<SubscriptionService>.value(
          value: MockSubscriptionService(hasStravaEntitlement: hasStravaEntitlement),
        ),
      ],
      child: localizedTestApp(
        theme: materialAppTheme,
        home: BikeDetailsPage(bikeId: bikeId),
      ),
    );
  }

  Setup setup(String id, String name, String bike) => Setup(
    id: id,
    name: name,
    datetime: DateTime(2024).toUtc(),
    datetimeLocal: DateTime(2024),
    tags: const {},
    bike: bike,
    person: null,
    bikeAdjustmentValues: const {},
    personAdjustmentValues: const {},
  );

  /// Seeds the database, then rebuilds the repository so it loads the rows into
  /// its caches, and pumps the page once the bike has arrived.
  Future<void> pumpPageWith(WidgetTester tester, Future<void> Function() writes) async {
    await tester.runAsync(() async {
      await writes();
      await Future<void>.delayed(Duration.zero);
    });

    appRepository.dispose();
    appRepository = AppRepository(database);

    await tester.pumpWidget(createWidgetUnderTest('bike1'));
    await tester.runAsync(() async {
      for (var attempts = 0; appRepository.bikes['bike1'] == null && attempts < 10; attempts++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('offers to start a test session only while Feedback is on', skip: _testSessionsHidden, (WidgetTester tester) async {
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
    });
    expect(find.textContaining('Test sessions'), findsNothing);

    appSettings.enableRating = true;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Test sessions (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No test sessions yet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Start Test Session'), findsOneWidget);
  });

  testWidgets('a test session card has the Edit and Remove menu', skip: _testSessionsHidden, (
    WidgetTester tester,
  ) async {
    final started = DateTime(2024, 2, 1, 9);
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      // Ended, so no pulsing badge keeps the page from settling.
      await appRepository.addTestSessions([
        TestSession(
          id: 'ts',
          bike: 'bike1',
          name: 'Rebound sweep',
          adjustmentIds: const [],
          startedAtUTC: started.toUtc(),
          startedAtLocal: started,
          endedAtUTC: started.add(const Duration(hours: 2)).toUtc(),
          endedAtLocal: started.add(const Duration(hours: 2)),
        ),
      ]);
    });
    appSettings.enableRating = true;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Test sessions (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Rebound sweep'), findsOneWidget);

    await tester.tap(find.byType(TestSessionOptionsMenu));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
  });

  testWidgets('shows the bike attachments', (WidgetTester tester) async {
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([
        Bike(
          id: 'bike1',
          name: 'Test Bike',
          person: null,
          attachments: [Attachment(extension: '.pdf', name: 'Frame Manual.pdf')],
        ),
      ]);
    });

    await tester.pumpAndSettle();

    expect(find.byType(AttachmentRow), findsOneWidget);
    expect(find.text('Frame Manual.pdf'), findsOneWidget);
  });

  testWidgets('counts the setups of this bike on the Analysis tile, without a date or table', (WidgetTester tester) async {
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([
        Bike(id: 'bike1', name: 'Test Bike', person: null),
        Bike(id: 'bike2', name: 'Other Bike', person: null),
      ]);
      await appRepository.addSetups([
        setup('s1', 'Alpha Setup', 'bike1'),
        setup('s2', 'Beta Setup', 'bike1'),
        setup('s3', 'Gamma Setup', 'bike2'),
      ]);
    });
    // The count ignores the global bike filter, like the analysis page.
    appRepository.filters.toggleBike('bike2');
    await tester.pumpAndSettle();

    final tile = find.widgetWithText(DetailsTile, 'Analysis');
    expect(tile, findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('2 setups')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.textContaining('2024')), findsNothing);
    expect(find.byType(SetupTable), findsNothing);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(BikeAnalysisPage), findsOneWidget);
    expect(find.text('Alpha Setup'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(BikeDetailsPage), findsOneWidget);
  });

  testWidgets('shows the Installation timeline tile only with the flag on, and it opens the timeline', (
    WidgetTester tester,
  ) async {
    appSettings.enableInstallationTimeline = false;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
    });
    final tile = find.widgetWithText(DetailsTile, 'Installation Timeline');
    expect(tile, findsNothing);

    appSettings.enableInstallationTimeline = true;
    await tester.pumpAndSettle();
    expect(tile, findsOneWidget);
    expect(find.byType(InstallationTimelineTable), findsNothing);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(InstallationTimelinePage), findsOneWidget);
  });

  testWidgets('the Installation timeline tile shows the date of the last change', (WidgetTester tester) async {
    appSettings.enableInstallationTimeline = true;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
    });
    final tile = find.widgetWithText(DetailsTile, 'Installation Timeline');
    expect(find.descendant(of: tile, matching: find.text('No history yet')), findsOneWidget);

    await tester.runAsync(() async {
      await appRepository.addComponents([
        Component(
          id: 'fork',
          name: 'Test Fork',
          componentType: ComponentType.fork,
          installations: [Installation.sinceBeginning(parent: 'bike1')],
        ),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.descendant(of: tile, matching: find.text('No changes yet')), findsOneWidget);

    await tester.runAsync(() async {
      await appRepository.addComponents([
        Component(
          id: 'shock',
          name: 'Test Shock',
          componentType: ComponentType.shock,
          installations: [
            BikeInstallation(bikeId: 'bike1', dateTimeUTC: DateTime.utc(2026, 3, 12), dateTimeLocal: DateTime(2026, 3, 12)),
          ],
        ),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    final date = DateFormat(appSettings.dateFormat, 'en').format(DateTime(2026, 3, 12));
    expect(find.descendant(of: tile, matching: find.text('Changed $date')), findsOneWidget);
  });

  testWidgets('hides an unset rider', (WidgetTester tester) async {
    appSettings.enablePerson = true;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
    });
    expect(find.byIcon(Person.iconData), findsNothing);
    expect(find.byIcon(Icons.person_off), findsNothing);
  });

  testWidgets('shows the rider, and a deleted one in red', (WidgetTester tester) async {
    appSettings.enablePerson = true;
    await pumpPageWith(tester, () async {
      await appRepository.addPersons([Person(id: 'p1', name: 'Alex')]);
      await appRepository.addBikes([
        Bike(id: 'bike1', name: 'Test Bike', person: 'deleted'),
        Bike(id: 'bike2', name: 'Other Bike', person: 'p1'),
      ]);
    });
    final missing = tester.widget<Text>(find.text('RIDER NOT FOUND'));
    expect(missing.style?.color, materialAppTheme.colorScheme.error);

    await tester.pumpWidget(createWidgetUnderTest('bike2'));
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);
  });

  testWidgets('keeps the "no Strava gear" row with the Strava entitlement', (WidgetTester tester) async {
    hasStravaEntitlement = true;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
    });
    expect(find.text('No Strava Gear linked to this bike.'), findsOneWidget);
  });

  testWidgets('shows the Open tasks tile only with tasks on; it counts by status and opens the open tasks', (
    WidgetTester tester,
  ) async {
    appSettings.enableTask = false;
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addTaskRules([
        TaskRule(
          name: 'Wash',
          tags: const {},
          association: const BikeTaskAssociation('bike1'),
          interval: const DurationThreshold(Duration(days: 10)),
        ),
      ]);
    });
    final tile = find.widgetWithText(DetailsTile, 'Open Tasks');
    expect(tile, findsNothing);

    appSettings.enableTask = true;
    await tester.pumpAndSettle();
    // Never done: overdue from the start.
    expect(find.descendant(of: tile, matching: find.text('1 overdue')), findsOneWidget);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(OpenTasksPage), findsOneWidget);
    expect(find.text('Wash'), findsOneWidget);
  });

  testWidgets('the Components tile counts the installed components and opens their list', (
    WidgetTester tester,
  ) async {
    await pumpPageWith(tester, () async {
      await appRepository.addBikes([Bike(id: 'bike1', name: 'Test Bike', person: null)]);
      await appRepository.addComponents([
        Component(
          id: 'fork',
          name: 'Test Fork',
          componentType: ComponentType.fork,
          installations: [Installation.sinceBeginning(parent: 'bike1')],
        ),
        Component(
          id: 'shock',
          name: 'Test Shock',
          componentType: ComponentType.shock,
          installations: [Installation.sinceBeginning(parent: 'bike1')],
        ),
      ]);
    });
    final tile = find.widgetWithText(DetailsTile, 'Components');
    expect(find.descendant(of: tile, matching: find.text('2 installed')), findsOneWidget);
    expect(find.byType(ComponentListCard), findsNothing);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(MountedComponentsPage), findsOneWidget);
    expect(find.byType(ComponentListCard), findsNWidgets(2));
  });
}
