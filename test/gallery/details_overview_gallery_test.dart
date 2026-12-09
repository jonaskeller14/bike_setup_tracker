// Renders every state of the bike and component overviews (BikeDetailsPage,
// ComponentDetailsPage: stats card, info card, tile grid) and the pages their
// tiles open, to PNGs in build/gallery/details_overview/ (git-ignored), for
// a quick visual check after changing them. Skipped by default (see
// dart_test.yaml); run it on demand with:
//
//   flutter test test/gallery/details_overview_gallery_test.dart --run-skipped
//
// overview_light.png and overview_dark.png hold everything on one page; each
// state is also written on its own.
//
// The states switch the feature flags that add or remove tiles and rows
// (tasks, subcomponents, installation timeline, riders, Strava), so the grid
// is shown with 1 to 4 tiles and the info card with and without each row.
//
// Names that start with "my" are user data.
//
// Besides the pictures, the second test checks that no state traps the user:
// every tile opens its page and Back returns, and the empty pages offer to
// add the first item.
@Tags(['gallery'])
library;

import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/l10n/l10n.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/component_stats.dart';
import 'package:bike_setup_tracker/models/person.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/models/strava/strava_gear.dart';
import 'package:bike_setup_tracker/models/task/task_association.dart';
import 'package:bike_setup_tracker/models/task/task_entry.dart';
import 'package:bike_setup_tracker/models/task/task_rule.dart';
import 'package:bike_setup_tracker/models/task/task_threshold/task_threshold.dart';
import 'package:bike_setup_tracker/pages/details/bike_details_page.dart';
import 'package:bike_setup_tracker/pages/details/component_details_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/setup_activity_analysis_service.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/widgets/details_tile_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/support/localized_test_app.dart';
import 'gallery_harness.dart';

class _MockSubscriptionService extends Mock implements SubscriptionService {
  _MockSubscriptionService({required this.hasStravaEntitlement});

  @override
  final bool hasStravaEntitlement;
}

class _MockSetupActivityAnalysisService extends Mock implements SetupActivityAnalysisService {}

const _viewHeight = 2400.0;

/// The pages the tiles open are cropped to one phone screen.
const _pageHeight = 800.0;

/// The repository keeps scheduling frames while its drift streams churn, so
/// `pumpAndSettle` may never return; advance time explicitly instead.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 80 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

// ---------------------------------------------------------------------------
// Seed data
// ---------------------------------------------------------------------------

const _fullBike = 'b-full';
const _bareBike = 'b-bare';
const _brokenBike = 'b-broken';
const _longBike = 'b-long';
const _wheel = 'c-wheel';
const _oldFork = 'c-old-fork';

DateTime _day(int day) => DateTime.utc(2026, 1, day);

Installation _onBike(String bikeId, [int day = 1]) =>
    BikeInstallation(bikeId: bikeId, dateTimeUTC: _day(day), dateTimeLocal: _day(day).toLocal());

Installation _onComponent(String parentId, [int day = 1]) =>
    ComponentInstallation(parentComponentId: parentId, dateTimeUTC: _day(day), dateTimeLocal: _day(day).toLocal());

final _persons = [
  Person(id: 'p-alex', name: 'myAlex'),
  Person(id: 'p-long', name: 'myAlexandra Maximiliane von Hohenberg-Rider'),
];

final _gears = [
  StravaGear(id: 'g-enduro', name: 'myStrava Enduro'),
  StravaGear(id: 'g-long', name: 'myStrava Gear With An Extraordinarily Long Name 2026'),
];

final _bikes = [
  Bike(
    id: _fullBike,
    name: 'myEnduro Bike',
    person: 'p-alex',
    stravaGear: 'g-enduro',
    notes: 'myNew chain and cassette in November. Rear axle creaks when wet.',
    initialStats: const ComponentStats(
      distance: 1250000,
      elevationGain: 31000,
      movingTime: Duration(hours: 84),
      activityCount: 46,
    ),
  ),
  Bike(id: _bareBike, name: 'myNew Bike', person: null),
  Bike(id: _brokenBike, name: 'myOld Hardtail', person: 'p-deleted', stravaGear: 'g-deleted'),
  Bike(
    id: _longBike,
    name: 'myEnduroBikeWithAnExtraordinarilyLongNameThatKeepsGoing 2026 Factory Edition',
    person: 'p-long',
    stravaGear: 'g-long',
    notes: 'myA long note that keeps going so the notes row has to wrap onto several lines at 320 px wide.',
  ),
];

final _components = [
  Component(id: 'c-fork', name: 'myFork 36', componentType: ComponentType.fork, installations: [_onBike(_fullBike)]),
  Component(id: 'c-shock', name: 'myShock X2', componentType: ComponentType.shock, installations: [_onBike(_fullBike)]),
  Component(
    id: _wheel,
    name: 'myFront Wheel',
    componentType: ComponentType.wheelFront,
    notes: 'myTrued in December, two spokes replaced.',
    initialStats: const ComponentStats(distance: 400000),
    installations: [_onBike(_brokenBike), _onBike(_fullBike, 8)],
  ),
  Component(
    id: 'c-wheel-rear',
    name: 'myRear Wheel',
    componentType: ComponentType.wheelRear,
    installations: [_onBike(_fullBike)],
  ),
  Component(
    id: 'c-tire',
    name: 'myFront Tire',
    componentType: ComponentType.tire,
    installations: [_onComponent(_wheel)],
  ),
  Component(
    id: 'c-rotor',
    name: 'myFront Rotor',
    componentType: ComponentType.brakeDisc,
    installations: [_onComponent(_wheel)],
  ),
  Component(
    id: 'c-brake',
    name: 'myFront Brake',
    componentType: ComponentType.brakeCalliper,
    installations: [_onBike(_fullBike)],
  ),
  Component(id: 'c-chain', name: 'myChain', componentType: ComponentType.chain, installations: [_onBike(_fullBike)]),
  Component(
    id: _oldFork,
    name: 'myOld Fork 34',
    componentType: ComponentType.fork,
    notes: 'myKept as a spare.',
    installations: [
      _onBike(_brokenBike),
      Uninstallation(dateTimeUTC: _day(10), dateTimeLocal: _day(10).toLocal()),
    ],
  ),
  Component(
    id: 'c-long-1',
    name: 'myForkWithAnExtraordinarilyLongNameThatKeepsGoing Factory Edition',
    componentType: ComponentType.fork,
    installations: [_onBike(_longBike)],
  ),
  Component(
    id: 'c-long-2',
    name: 'myShockWithAnExtraordinarilyLongNameThatKeepsGoing Factory Edition',
    componentType: ComponentType.shock,
    installations: [_onBike(_longBike)],
  ),
];

TaskRule _rule(String id, String name, TaskAssociation association, int intervalDays) => TaskRule(
  id: id,
  name: name,
  tags: const {},
  association: association,
  interval: DurationThreshold(Duration(days: intervalDays)),
);

final _rules = [
  _rule('t-fork', 'myService fork lowers', const ComponentTaskAssociation('c-fork'), 50),
  _rule('t-bleed', 'myBleed brakes', const BikeTaskAssociation(_fullBike), 30),
  _rule('t-wash', 'myWash and lube', const BikeTaskAssociation(_fullBike), 10),
  _rule('t-true', 'myTrue the wheel', const ComponentTaskAssociation(_wheel), 60),
  _rule('t-spokes', 'myCheck spoke tension', const ComponentTaskAssociation(_wheel), 20),
  _rule(
    't-long',
    'myAVeryLongTaskNameThatKeepsGoingAndGoing Before Every Race Weekend',
    const BikeTaskAssociation(_longBike),
    7,
  ),
];

/// No entry keeps a rule overdue; a recent one makes it due or upcoming.
final _entries = [
  for (final (rule, daysAgo) in const [('t-bleed', 27), ('t-wash', 2), ('t-spokes', 18)])
    TaskEntry(
      name: 'myDone',
      taskRule: rule,
      dateTimeUTC: DateTime.now().toUtc().subtract(Duration(days: daysAgo)),
      dateTimeLocal: DateTime.now().subtract(Duration(days: daysAgo)),
    ),
];

final _setups = [
  for (var i = 0; i < 24; i++)
    Setup(
      id: 's$i',
      name: 'mySetup${i + 1}',
      datetime: DateTime.utc(2026, 2, 1 + i, 9),
      datetimeLocal: DateTime.utc(2026, 2, 1 + i, 9).toLocal(),
      tags: const {},
      bike: _fullBike,
      person: null,
      bikeAdjustmentValues: const {},
      personAdjustmentValues: const {},
    ),
];

class _World {
  final AppDatabase database;
  final AppRepository repository;
  final AppSettings settings;

  _World(this.database, this.repository, this.settings);

  /// Writes through one repository, then reads it back through a fresh one,
  /// the way an app launch does.
  static Future<_World> create() async {
    final database = AppDatabase.memory();
    final writer = AppRepository(database);
    await writer.addPersons(_persons);
    await writer.setStravaGears(_gears);
    await writer.addBikes(_bikes);
    await writer.addComponents(_components);
    await writer.addTaskRules(_rules);
    await writer.addTaskEntries(_entries);
    for (final setup in _setups) {
      await writer.addSetups([setup]);
    }
    await _waitFor(() => writer.setups.length == _setups.length);
    await writer.disposeAndAwaitCancellation();

    final repository = AppRepository(database);
    await _waitFor(
      () =>
          repository.setups.length == _setups.length &&
          repository.components.length == _components.length &&
          repository.taskEntries.length == _entries.length &&
          repository.stravaGears.length == _gears.length,
    );
    final settings = AppSettings()
      ..showOnboarding = false
      ..enablePerson = true
      ..enableTask = true
      ..enableInstallationTimeline = true
      ..enableInstallOnComponent = true;
    return _World(database, repository, settings);
  }

  Future<void> dispose() async {
    await repository.disposeAndAwaitCancellation();
    settings.dispose();
    await database.close();
  }
}

// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// States
// ---------------------------------------------------------------------------

/// Feature flags of one state; everything on unless switched off.
class _Flags {
  final bool tasks;
  final bool timeline;
  final bool subcomponents;
  final bool persons;
  final bool strava;

  const _Flags({
    this.tasks = true,
    this.timeline = true,
    this.subcomponents = true,
    this.persons = true,
    this.strava = true,
  });
}

/// Drives a pumped overview into its state, e.g. opens one of its tiles.
typedef _Act = Future<void> Function(WidgetTester tester, AppLocalizations l10n);

_Act _openTile(String Function(AppLocalizations l10n) title) => (tester, l10n) async {
  await tester.tap(find.descendant(of: find.byType(DetailsTile), matching: find.text(title(l10n))));
  await _settle(tester);
};

class _State {
  final String slug;
  final String label;
  final String? bikeId;
  final String? componentId;
  final _Flags flags;
  final double width;
  final double textScale;
  final Locale locale;
  final _Act? act;

  const _State(
    this.slug,
    this.label, {
    this.bikeId,
    this.componentId,
    this.flags = const _Flags(),
    this.width = 360,
    this.textScale = 1,
    this.locale = const Locale('en'),
    this.act,
  });
}

final _states = [
  const _State('bike_full', 'Bike · every flag on: 4 tiles', bikeId: _fullBike),
  const _State('bike_no_tasks', 'Bike · tasks off: 3 tiles', bikeId: _fullBike, flags: _Flags(tasks: false)),
  const _State('bike_no_timeline', 'Bike · timeline off: 3 tiles', bikeId: _fullBike, flags: _Flags(timeline: false)),
  const _State(
    'bike_minimal',
    'Bike · tasks, timeline, riders and Strava off: 2 tiles',
    bikeId: _fullBike,
    flags: _Flags(tasks: false, timeline: false, persons: false, strava: false),
  ),
  const _State('bike_no_persons', 'Bike · riders off', bikeId: _fullBike, flags: _Flags(persons: false)),
  const _State(
    'bike_no_strava',
    'Bike · no Strava entitlement: no stats, no gear row',
    bikeId: _fullBike,
    flags: _Flags(strava: false),
  ),
  const _State(
    'bike_bare',
    'Bike · new: no rider, no tasks, no components, no Strava',
    bikeId: _bareBike,
    flags: _Flags(strava: false),
  ),
  const _State('bike_bare_strava', 'Bike · new, Strava on: "No Strava gear" row', bikeId: _bareBike),
  const _State('bike_broken', 'Bike · rider and Strava gear deleted', bikeId: _brokenBike),
  const _State('bike_long_320', 'Bike · long names, 320 px', bikeId: _longBike, width: 320),
  const _State('bike_de_320', 'Bike · German, 320 px', bikeId: _fullBike, width: 320, locale: Locale('de')),
  const _State('bike_scale', 'Bike · text scale 1.3', bikeId: _fullBike, textScale: 1.3),
  const _State(
    'bike_de_320_scale',
    'Bike · German, 320 px, text scale 1.3',
    bikeId: _fullBike,
    width: 320,
    textScale: 1.3,
    locale: Locale('de'),
  ),
  const _State('bike_wide', 'Bike · 800 px (tablet)', bikeId: _fullBike, width: 800),
  const _State('component_full', 'Component · every flag on: 4 tiles', componentId: _wheel),
  const _State(
    'component_no_subcomponents',
    'Component · subcomponents off: 3 tiles',
    componentId: _wheel,
    flags: _Flags(subcomponents: false),
  ),
  const _State(
    'component_no_tasks',
    'Component · tasks off: 3 tiles',
    componentId: _wheel,
    flags: _Flags(tasks: false),
  ),
  const _State(
    'component_minimal',
    'Component · tasks, subcomponents, timeline off, simple history: 1 tile',
    componentId: 'c-fork',
    flags: _Flags(tasks: false, subcomponents: false, timeline: false),
  ),
  const _State(
    'component_nested',
    'Component · on a wheel: wheel and bike rows, no subcomponents tile',
    componentId: 'c-tire',
  ),
  const _State('component_unmounted', 'Component · not installed', componentId: _oldFork),
  const _State(
    'component_no_strava',
    'Component · no Strava entitlement',
    componentId: _wheel,
    flags: _Flags(strava: false),
  ),
  const _State('component_de_320', 'Component · German, 320 px', componentId: _wheel, width: 320, locale: Locale('de')),
  const _State('component_scale', 'Component · text scale 1.3', componentId: _wheel, textScale: 1.3),
  _State(
    'page_bike_open_tasks',
    'Page · open tasks of the bike',
    bikeId: _fullBike,
    act: _openTile((l10n) => l10n.taskOpenTasksTitle),
  ),
  _State(
    'page_bike_components',
    'Page · components of the bike',
    bikeId: _fullBike,
    act: _openTile((l10n) => l10n.detailsComponentsTitle),
  ),
  _State(
    'page_bare_open_tasks',
    'Page · open tasks, none yet',
    bikeId: _bareBike,
    act: _openTile((l10n) => l10n.taskOpenTasksTitle),
  ),
  _State(
    'page_bare_components',
    'Page · components, none yet',
    bikeId: _bareBike,
    act: _openTile((l10n) => l10n.detailsComponentsTitle),
  ),
  _State(
    'page_component_subcomponents',
    'Page · subcomponents of the wheel',
    componentId: _wheel,
    act: _openTile((l10n) => l10n.detailsSubcomponentsTitle),
  ),
  _State(
    'page_component_history',
    'Page · history of the wheel',
    componentId: _wheel,
    act: _openTile((l10n) => l10n.componentDetailsHistory),
  ),
];

// ---------------------------------------------------------------------------
// Harness
// ---------------------------------------------------------------------------

SetupActivityAnalysisService _activityService() {
  final service = _MockSetupActivityAnalysisService();
  when(() => service.hasAnyActivity).thenReturn(false);
  when(() => service.setupActivityCounts).thenReturn(const {});
  when(() => service.setupActivityCountsLoaded).thenReturn(true);
  when(() => service.setupActivityCountsFailed).thenReturn(false);
  when(service.getSetupActivityCounts).thenAnswer((_) async => const {});
  return service;
}

const _shotKey = ValueKey('overview-shot');

Widget _app(_World world, ThemeData theme, _State s) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AppSettings>.value(value: world.settings),
    ChangeNotifierProvider<AppRepository>.value(value: world.repository),
    ChangeNotifierProvider<SetupActivityAnalysisService>.value(value: _activityService()),
    ChangeNotifierProvider<SubscriptionService>.value(
      value: _MockSubscriptionService(hasStravaEntitlement: s.flags.strava),
    ),
  ],
  child: RepaintBoundary(
    key: _shotKey,
    child: localizedTestApp(
      key: ValueKey(s.slug),
      debugShowCheckedModeBanner: false,
      theme: theme,
      locale: s.locale,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(s.textScale)),
          child: switch (s.bikeId) {
            final bikeId? => BikeDetailsPage(bikeId: bikeId),
            null => ComponentDetailsPage(componentId: s.componentId!),
          },
        ),
      ),
    ),
  ),
);

/// Pumps a fresh overview for [s], with its flags, and drives it into its state.
Future<void> _pumpState(WidgetTester tester, _World world, ThemeData theme, _State s) async {
  // A pushed page at phone height, so its centred empty state is in the shot.
  tester.view.physicalSize = Size(s.width, s.act == null ? _viewHeight : _pageHeight);
  await tester.pumpWidget(const SizedBox());
  world.settings
    ..enableTask = s.flags.tasks
    ..enableInstallationTimeline = s.flags.timeline
    ..enableInstallOnComponent = s.flags.subcomponents
    ..enablePerson = s.flags.persons;
  await tester.pumpWidget(_app(world, theme, s));
  await _settle(tester);
  await s.act?.call(tester, lookupAppLocalizations(s.locale));
}

/// The overview down to the end of its content; a pushed page as one screen.
Rect _cropOf(WidgetTester tester, _State s) {
  if (s.act != null) return Rect.fromLTWH(0, 0, s.width, _pageHeight);
  final scroll = find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical);
  final content = find.descendant(of: scroll.first, matching: find.byType(Column)).first;
  final bottom = tester.getRect(content).bottom.clamp(200.0, _viewHeight);
  return Rect.fromLTWH(0, 0, s.width, bottom);
}

void main() {
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory output;
  late _World world;

  setUpAll(() async => output = await prepareGallery('details_overview'));

  // A repository built inside the widget-test zone deadlocks on its first write.
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      (call) async => Directory.systemTemp.path,
    );
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    world = await _World.create();
  });

  tearDown(() async {
    await world.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      null,
    );
  });

  for (final (name, theme, background, textColor) in galleryThemes) {
    testWidgets('renders the $name gallery', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      final session = GallerySession(tester, output, themeName: name, background: background, textColor: textColor);

      for (final s in _states) {
        await _pumpState(tester, world, theme, s);
        final title = '${s.label} · ${s.width.round()} px';
        expect(tester.takeException(), isNull, reason: '"$title" overflows or throws');
        await session.add(s.slug, title, tester.renderObject(find.byKey(_shotKey)), crop: _cropOf(tester, s));
      }

      await tester.pumpWidget(const SizedBox());
      await session.finish();
    });
  }

  testWidgets('no state traps the user', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    final theme = galleryThemes.first.$2;

    for (final s in _states.where((s) => s.act == null)) {
      await _pumpState(tester, world, theme, s);
      final tiles = find.byType(DetailsTile);
      expect(tiles, findsWidgets, reason: '${s.label}: no tiles');

      // Every tile opens its page, and Back returns to the overview.
      for (var i = 0; i < tiles.evaluate().length; i++) {
        final routeCount = find.byType(Scaffold, skipOffstage: false).evaluate().length;
        await tester.tap(tiles.at(i));
        await _settle(tester);
        expect(
          find.byType(Scaffold, skipOffstage: false).evaluate().length,
          greaterThan(routeCount),
          reason: '${s.label}: tile $i opens nothing',
        );
        // Not pageBack(): it finds the button by its English tooltip.
        await tester.tap(find.byType(BackButton));
        await _settle(tester);
        expect(find.byType(DetailsTile), findsWidgets, reason: '${s.label}: Back from tile $i');
      }
      expect(tester.takeException(), isNull, reason: s.label);
    }

    // The empty pages offer to add the first item.
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final (slug, add) in [('page_bare_open_tasks', l10n.taskAdd), ('page_bare_components', l10n.addComponent)]) {
      await _pumpState(tester, world, theme, _states.firstWhere((s) => s.slug == slug));
      expect(find.widgetWithText(FilledButton, add), findsOneWidget, reason: '$slug: no way to add one');
    }
  });
}
