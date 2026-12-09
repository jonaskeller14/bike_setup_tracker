import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/models/app_hint.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/app_hint_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/hints/app_hint_slot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../goldens/support/localized_test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late AppRepository repository;
  late AppSettings settings;
  late AppHintService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    database = AppDatabase.memory();
    repository = AppRepository(database);
    settings = AppSettings();
    await settings.loadAppSettings();

    final firstBike = Bike(name: 'First', person: null);
    await repository.addBikes([firstBike, Bike(name: 'Second', person: null)]);
    await repository.addComponents([
      Component(
        name: 'Chain',
        componentType: ComponentType.chain,
        installations: [Installation.sinceBeginning(parent: firstBike.id)],
      ),
    ]);
    final now = DateTime.now();
    await repository.addSetups([
      Setup(
        datetime: now.toUtc(),
        datetimeLocal: now,
        tags: const {},
        bike: firstBike.id,
        person: null,
        bikeAdjustmentValues: const {},
        personAdjustmentValues: const {},
      ),
    ]);
    // Let the streams deliver these rows before the hints read them.
    await Future<void>.delayed(const Duration(milliseconds: 100));

    service = AppHintService(appRepository: repository, appSettings: settings);
    await service.load();
    service.update(appRepository: repository, appSettings: settings);
  });

  tearDown(() async {
    service.dispose();
    // Closing the database right after dispose() races its fire-and-forget
    // subscription cancellation and can hang; wait for cancellation first.
    await repository.disposeAndAwaitCancellation();
    settings.dispose();
    await database.close();
  });

  Widget buildSubject([
    AppHintPlacement placement = AppHintPlacement.garageHeader,
    Locale locale = const Locale('en'),
  ]) => localizedTestApp(
    locale: locale,
    theme: materialAppTheme,
    home: Scaffold(
      body: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: repository),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: service),
        ],
        child: AppHintSlot(placement: placement),
      ),
    ),
  );

  testWidgets('renders no widget when no hint is active', (tester) async {
    await service.dismiss(AppHint.garageGesturesV1);

    await tester.pumpWidget(buildSubject());

    expect(find.text('Gestures in Garage'), findsNothing);
  });

  testWidgets('dismisses the Garage hint and persists its status', (tester) async {
    await tester.pumpWidget(buildSubject());

    expect(find.text('Gestures in Garage').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Skip').hitTestable());
    await tester.pumpAndSettle();

    expect(find.text('Gestures in Garage'), findsNothing);
    expect(service.statusOf(AppHint.garageGesturesV1), AppHintStatus.dismissed);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('app_hint.garageGesturesV1.status'), 'dismissed');
  });

  testWidgets('completes the Task hint after enabling Tasks', (tester) async {
    await tester.pumpWidget(buildSubject(AppHintPlacement.setupHeader));

    expect(find.text('Activate Tasks'), findsOneWidget);
    await tester.tap(find.text('Activate Tasks'));
    await tester.pumpAndSettle();

    expect(settings.enableTask, isTrue);
    expect(service.statusOf(AppHint.setupTasksV1), AppHintStatus.completed);
    expect(find.text('Activate Tasks'), findsNothing);
  });

  testWidgets('the build 44 deck turns on Subcomponents mid-deck and ends on Attachments', (tester) async {
    SharedPreferences.setMockInitialValues({'app_hint.releaseBaselineBuild': 43});
    service.dispose();
    service = AppHintService(appRepository: repository, appSettings: settings, currentBuild: 44);
    await tester.runAsync(service.load);
    service.update(appRepository: repository, appSettings: settings);

    await tester.pumpWidget(buildSubject());
    expect(find.text('Your filters are remembered').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Next').hitTestable());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Turn on').hitTestable());
    await tester.pumpAndSettle();
    expect(settings.enableInstallOnComponent, isTrue);
    expect(service.statusOf(AppHint.release44), AppHintStatus.unseen);
    expect(find.text('Attachments').hitTestable(), findsOneWidget);

    expect(find.text('Turn on'), findsNothing);
    await tester.tap(find.text('Got it').hitTestable());
    await tester.pumpAndSettle();
    expect(service.statusOf(AppHint.release44), AppHintStatus.dismissed);
    expect(find.text('Attachments'), findsNothing);
  });

  Future<void> useBuild46(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'app_hint.releaseBaselineBuild': 45});
    service.dispose();
    service = AppHintService(appRepository: repository, appSettings: settings, currentBuild: 46);
    await tester.runAsync(service.load);
    service.update(appRepository: repository, appSettings: settings);
  }

  testWidgets('the build 46 hint opens the language sheet and completes once a language is picked', (tester) async {
    await useBuild46(tester);

    await tester.pumpWidget(buildSubject(AppHintPlacement.garageHeader, const Locale('de')));
    expect(find.text('Jetzt in 6 Sprachen').hitTestable(), findsOneWidget);

    await tester.tap(find.text('Sprache wählen').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();

    expect(settings.localeCode, 'en');
    expect(service.statusOf(AppHint.release46), AppHintStatus.completed);
    expect(find.text('Jetzt in 6 Sprachen'), findsNothing);
  });

  testWidgets('the build 46 hint stays when the language sheet is closed without a choice', (tester) async {
    await useBuild46(tester);

    await tester.pumpWidget(buildSubject());
    await tester.tap(find.text('Choose language').hitTestable());
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(settings.localeCode, isNull);
    expect(service.statusOf(AppHint.release46), AppHintStatus.unseen);
    expect(find.text('Now in 6 languages').hitTestable(), findsOneWidget);
  });

  testWidgets('the build 45 deck turns on Tasks with its intervals and completes', (tester) async {
    SharedPreferences.setMockInitialValues({'app_hint.releaseBaselineBuild': 44});
    settings
      ..enableTask = false
      ..enableTaskInterval = false;
    service.dispose();
    service = AppHintService(appRepository: repository, appSettings: settings, currentBuild: 45);
    await tester.runAsync(service.load);
    service.update(appRepository: repository, appSettings: settings);

    await tester.pumpWidget(buildSubject());
    expect(find.text('Fork & shock catalog').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Next').hitTestable());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Turn on Tasks').hitTestable());
    await tester.pumpAndSettle();
    expect(settings.enableTask, isTrue);
    expect(settings.enableTaskInterval, isTrue);
    expect(service.statusOf(AppHint.release45), AppHintStatus.completed);
    expect(find.text('Recommended tasks'), findsNothing);
  });

  testWidgets('the build 48 deck turns on Setup Guides, moves on to the charts and ends on Got it', (tester) async {
    SharedPreferences.setMockInitialValues({'app_hint.releaseBaselineBuild': 47});
    service.dispose();
    service = AppHintService(appRepository: repository, appSettings: settings, currentBuild: 48);
    await tester.runAsync(service.load);
    service.update(appRepository: repository, appSettings: settings);

    await tester.pumpWidget(buildSubject());
    expect(find.text('Setup Guides').hitTestable(), findsOneWidget);
    expect(settings.enableSetupGuides, isFalse);

    await tester.tap(find.text('Turn on').hitTestable());
    await tester.pumpAndSettle();
    expect(settings.enableSetupGuides, isTrue);
    expect(service.statusOf(AppHint.release48), AppHintStatus.unseen);
    expect(find.text('Sharper charts').hitTestable(), findsOneWidget);

    await tester.tap(find.text('Got it').hitTestable());
    await tester.pumpAndSettle();
    expect(service.statusOf(AppHint.release48), AppHintStatus.dismissed);
    expect(find.text('Sharper charts'), findsNothing);
  });

  testWidgets('the build 48 deck offers no button when Setup Guides are already on', (tester) async {
    SharedPreferences.setMockInitialValues({'app_hint.releaseBaselineBuild': 47});
    settings.enableSetupGuides = true;
    service.dispose();
    service = AppHintService(appRepository: repository, appSettings: settings, currentBuild: 48);
    await tester.runAsync(service.load);
    service.update(appRepository: repository, appSettings: settings);

    await tester.pumpWidget(buildSubject());
    expect(find.text('Setup Guides').hitTestable(), findsOneWidget);
    expect(find.text('Turn on'), findsNothing);
  });
}
