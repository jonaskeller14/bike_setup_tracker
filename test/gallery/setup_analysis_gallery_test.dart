// Renders every state of the analysis pages (ComponentAnalysisPage and
// BikeAnalysisPage: chart switcher, quick picks, setup table) to PNGs in
// build/gallery/setup_analysis/ (git-ignored), for a quick visual check after
// changing them. Skipped by default (see dart_test.yaml); run it on demand with:
//
//   flutter test test/gallery/setup_analysis_gallery_test.dart --run-skipped
//
// overview_light.png and overview_dark.png hold everything on one page; each
// state is also written on its own, once 320 px and once 800 px wide, plus a
// few German shots at 320 px (the longest labels).
//
// Names that start with "my" are user data (Bike.name, Component.name,
// Adjustment.name, Setup.name). Anything else on screen (Analysis, segment
// and chip labels, the info sheet, placeholders) comes from the UI.
//
// Each component state gets its own bike and fork with its own adjustments, so
// the component page (which shows the setups holding a value of the fork's
// adjustments) sees only that state's setups. The bike page is shown for a
// front tire replaced on day 5, whose two pressures merge into one column.
//
// Besides the pictures, the second test checks that no state traps the user:
// the empty table gets its columns back, a custom pick returns to a rule, and
// the locked histogram says why and offers the plans.
@Tags(['gallery'])
library;

import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/l10n/l10n.dart';
import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/pages/details/bike_analysis_page.dart';
import 'package:bike_setup_tracker/pages/details/component_analysis_page.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/setup_activity_analysis_service.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/widgets/chips/setup_quick_pick_chip.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_chart_switcher.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_table.dart';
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

const _narrow = 320.0;
const _wide = 800.0;

/// Tall enough for chart and table; each shot is cropped to the page content.
const _viewHeight = 2400.0;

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

// ---- Seed data ----

/// One bike + fork per component state.
class _Fork {
  final int n;
  final int setupCount;
  final String name;
  final List<String> adjustmentNames;
  final bool hasAdjustments;
  final Set<int> bookmarked;
  final String setupName;

  const _Fork(
    this.n, {
    this.setupCount = 6,
    String? name,
    this.adjustmentNames = const ['myRebound', 'myCompression', 'myPressure'],
    this.hasAdjustments = true,
    this.bookmarked = const {},
    this.setupName = 'mySetup',
  }) : name = name ?? 'myFork$n';

  String get bikeId => 'bike-$n';
  String get id => 'fork-$n';
  String adjustmentId(int i) => 'adj-$n-$i';
  String setupId(int i) => 'c$n-s$i';

  List<Adjustment> get adjustments => !hasAdjustments
      ? const []
      : [
          StepAdjustment(
            id: adjustmentId(0),
            name: adjustmentNames[0],
            notes: '',
            unit: AdjustmentUnit.fromLegacy('clicks'),
            min: 0,
            max: 20,
            step: 1,
            visualization: StepAdjustmentVisualization.slider,
          ),
          StepAdjustment(
            id: adjustmentId(1),
            name: adjustmentNames[1],
            notes: '',
            unit: AdjustmentUnit.fromLegacy('clicks'),
            min: 0,
            max: 16,
            step: 1,
            visualization: StepAdjustmentVisualization.slider,
          ),
          NumericalAdjustment(
            id: adjustmentId(2),
            name: adjustmentNames[2],
            notes: null,
            unit: AdjustmentUnit.fromLegacy('psi'),
          ),
        ];

  Component get component => Component(
    id: id,
    name: name,
    componentType: ComponentType.fork,
    installations: [Installation.sinceBeginning(parent: bikeId)],
    adjustments: adjustments,
  );

  /// Oldest first; values wander so the charts have something to draw.
  List<Setup> get setups => [
    for (var i = 0; i < setupCount; i++)
      Setup(
        id: setupId(i),
        name: '$setupName${i + 1}',
        datetime: DateTime(2026, 3, 1 + i, 9).toUtc(),
        datetimeLocal: DateTime(2026, 3, 1 + i, 9),
        isBookmarked: bookmarked.contains(i),
        tags: const {},
        bike: bikeId,
        person: null,
        bikeAdjustmentValues: {
          adjustmentId(0): StepValue(const [8, 10, 9, 12, 11, 13, 10, 14, 12, 9, 11, 13][i % 12]),
          adjustmentId(1): StepValue(const [4, 6, 5, 7, 6, 8, 5, 9, 7, 6][i % 10]),
          adjustmentId(2): NumericalValue(62.0 + (i * 3) % 9),
        },
        personAdjustmentValues: const {},
      ),
  ];
}

const _main = _Fork(1);
const _many = _Fork(2, setupCount: 14);
const _bookmarks = _Fork(3, bookmarked: {1, 3});
const _noSetups = _Fork(4, setupCount: 0);
const _noAdjustments = _Fork(5, setupCount: 0, hasAdjustments: false);
const _long = _Fork(
  6,
  name: 'myForkWithAnExtraordinarilyLongNameThatKeepsGoing 2026 Factory Edition',
  adjustmentNames: [
    'myLowSpeedReboundWithAVeryLongName',
    'myHighSpeedCompressionWithAVeryLongName',
    'myAirSpringPressureWithAVeryLongName',
  ],
  setupName: 'myVeryLongSetupNameThatKeepsGoingAndGoing',
);
const _history = _Fork(8, setupCount: 30);
const _few = _Fork(9, setupCount: 3);
const _forks = [_main, _many, _bookmarks, _noSetups, _noAdjustments, _long, _history, _few];

/// Front tire A replaced by tire B on day 5 (merged into one bike column).
const _tireBikeId = 'bike-7';

Installation _onWheel(int day) => ComponentInstallation(
  parentComponentId: 'wheel-7',
  dateTimeUTC: DateTime.utc(2026, 1, day),
  dateTimeLocal: DateTime(2026, 1, day),
);

List<Component> get _tireComponents => [
  Component(
    id: 'wheel-7',
    name: 'myFrontWheel',
    componentType: ComponentType.wheelFront,
    installations: [
      BikeInstallation(bikeId: _tireBikeId, dateTimeUTC: DateTime.utc(2026, 1, 1), dateTimeLocal: DateTime(2026, 1, 1)),
    ],
  ),
  Component(
    id: 'tire-a',
    name: 'myTireA',
    componentType: ComponentType.tire,
    installations: [
      _onWheel(1),
      Uninstallation(dateTimeUTC: DateTime.utc(2026, 1, 5), dateTimeLocal: DateTime(2026, 1, 5)),
    ],
    adjustments: [
      NumericalAdjustment(id: 'pa', name: 'myPressure', notes: null, unit: AdjustmentUnit.fromLegacy('psi')),
    ],
  ),
  Component(
    id: 'tire-b',
    name: 'myTireB',
    componentType: ComponentType.tire,
    installations: [_onWheel(5)],
    adjustments: [
      NumericalAdjustment(id: 'pb', name: 'myPressure', notes: null, unit: AdjustmentUnit.fromLegacy('psi')),
    ],
  ),
];

List<Setup> get _tireSetups => [
  for (final (i, (day, adjustment, value)) in const [
    (2, 'pa', 25.0),
    (3, 'pa', 24.0),
    (4, 'pa', 26.0),
    (6, 'pb', 22.0),
    (8, 'pb', 23.0),
  ].indexed)
    Setup(
      id: 'b7-s$i',
      name: 'mySetup${i + 1}',
      datetime: DateTime.utc(2026, 1, day, 12),
      datetimeLocal: DateTime.utc(2026, 1, day, 12).toLocal(),
      tags: const {},
      bike: _tireBikeId,
      person: null,
      bikeAdjustmentValues: {adjustment: NumericalValue(value)},
      personAdjustmentValues: const {},
    ),
];

/// Strava activities ridden per setup, for the histogram states.
final _activityCounts = {
  for (var i = 0; i < _main.setupCount; i++) _main.setupId(i): const [3, 5, 2, 7, 4, 6][i],
  'b7-s0': 3,
  'b7-s1': 1,
  'b7-s2': 4,
  'b7-s3': 2,
  'b7-s4': 5,
};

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
    final setups = [for (final fork in _forks) ...fork.setups, ..._tireSetups];
    await writer.addBikes([
      for (final fork in _forks) Bike(id: fork.bikeId, name: 'myBike${fork.n}', person: null),
      Bike(id: _tireBikeId, name: 'myBike7', person: null),
    ]);
    await writer.addComponents([for (final fork in _forks) fork.component, ..._tireComponents]);
    for (final setup in setups) {
      await writer.addSetups([setup]);
    }
    await _waitFor(() => writer.setups.length == setups.length);
    await writer.disposeAndAwaitCancellation();

    final repository = AppRepository(database);
    await _waitFor(
      () => repository.setups.length == setups.length && repository.components.length == _forks.length + 3,
    );
    final settings = AppSettings()..showOnboarding = false;
    return _World(database, repository, settings);
  }

  Future<void> dispose() async {
    await repository.disposeAndAwaitCancellation();
    settings.dispose();
    await database.close();
  }
}

// ---- States ----

typedef _Act = Future<void> Function(WidgetTester tester, AppLocalizations l10n);

Future<void> _showChart(WidgetTester tester, String segment) async {
  await tester.tap(find.descendant(of: find.byType(SegmentedButton<SetupChartType>), matching: find.text(segment)));
  await _settle(tester);
}

/// Taps the cycling quick-pick chip until it shows [label].
Future<void> _pick(WidgetTester tester, String label) async {
  final chip = find.byType(SetupQuickPickChip);
  for (var taps = 0; taps < 4 && find.descendant(of: chip, matching: find.text(label)).evaluate().isEmpty; taps++) {
    await tester.tap(chip);
    await _settle(tester);
  }
}

Future<void> _openColumns(WidgetTester tester, AppLocalizations l10n) async {
  await tester.tap(find.widgetWithText(FilterChip, l10n.columnsLabel));
  await _settle(tester);
}

Future<void> _closeSheet(WidgetTester tester) async {
  // The barrier above the sheet.
  await tester.tapAt(const Offset(10, 10));
  await _settle(tester);
}

Future<void> _radial(WidgetTester t, AppLocalizations l10n) => _showChart(t, l10n.chartSegmentRadial);

Future<void> _histogram(WidgetTester t, AppLocalizations l10n) => _showChart(t, l10n.chartSegmentHistogram);

Future<void> _noColumns(WidgetTester tester, AppLocalizations l10n) async {
  await _openColumns(tester, l10n);
  await tester.tap(find.byTooltip(l10n.deselectAll));
  await _settle(tester);
  await _closeSheet(tester);
}

Future<void> _last10(WidgetTester t, AppLocalizations l10n) => _pick(t, l10n.setupQuickPickLast(10));

Future<void> _all(WidgetTester t, AppLocalizations l10n) => _pick(t, l10n.setupQuickPickAll);

Future<void> _allRadial(WidgetTester t, AppLocalizations l10n) async {
  await _all(t, l10n);
  await _radial(t, l10n);
}

Future<void> _bookmarked(WidgetTester t, AppLocalizations l10n) => _pick(t, l10n.setupQuickPickBookmarked);

/// Ticks the oldest row on the first page (not part of "Last 3").
Future<void> _custom(WidgetTester tester, AppLocalizations l10n) async {
  await tester.tap(find.descendant(of: find.byType(SetupTable), matching: find.text('mySetup2')));
  await _settle(tester);
}

/// Unticks every row: the header checkbox goes partly → all → none.
Future<void> _none(WidgetTester tester, AppLocalizations l10n) async {
  for (var i = 0; i < 2; i++) {
    await tester.tap(find.byKey(const ValueKey('select-all-setups')));
    await _settle(tester);
  }
}

/// Opens the app bar's info sheet (on the chart that is showing).
Future<void> _info(WidgetTester tester, AppLocalizations l10n) async {
  await tester.tap(find.byTooltip(l10n.hintLearnMore));
  await _settle(tester);
}

Future<void> _radialInfo(WidgetTester t, AppLocalizations l10n) async {
  await _radial(t, l10n);
  await _info(t, l10n);
}

class _State {
  final String slug;
  final String title;

  /// The component page of this fork; without one, the page of [bikeId].
  final _Fork? fork;
  final String? bikeId;
  final _Act? act;
  final bool entitlement;
  final bool activities;
  final bool bookmarks;
  final List<double> widths;
  final Locale locale;

  const _State(
    this.slug,
    this.title, {
    this.fork,
    this.bikeId,
    this.act,
    this.entitlement = false,
    this.activities = false,
    this.bookmarks = false,
    this.widths = const [_narrow, _wide],
    this.locale = const Locale('en'),
  });
}

const _states = [
  _State('component_line', 'Component · Line chart (default, Last 3)', fork: _main),
  _State('component_radial', 'Component · Radial chart', fork: _main, act: _radial),
  _State(
    'component_histogram',
    'Component · Histogram (Strava entitlement, activity counts)',
    fork: _main,
    act: _histogram,
    entitlement: true,
    activities: true,
  ),
  _State(
    'component_histogram_locked',
    'Component · Histogram locked (no entitlement)',
    fork: _main,
    act: _histogram,
    activities: true,
  ),
  _State('component_no_setups', 'Component · No setups', fork: _noSetups),
  _State('component_no_adjustments', 'Component · No adjustments', fork: _noAdjustments),
  _State('component_no_columns', 'Component · No columns (all deselected)', fork: _main, act: _noColumns),
  _State('component_last10', 'Component · Last 10 of 14 setups', fork: _many, act: _last10),
  _State('component_few', 'Component · 3 setups: opens on All, the only pick', fork: _few),
  _State('component_all', 'Component · All of 30 setups (line chart)', fork: _history, act: _all),
  _State('component_all_radial', 'Component · All of 30 setups (radial chart)', fork: _history, act: _allRadial),
  _State(
    'component_bookmarked',
    'Component · Bookmarked (2 bookmarked setups)',
    fork: _bookmarks,
    act: _bookmarked,
    bookmarks: true,
  ),
  _State('component_custom', 'Component · Custom (mySetup2 ticked)', fork: _main, act: _custom),
  _State('component_none', 'Component · None selected (every row unticked)', fork: _main, act: _none),
  _State('component_long_names', 'Component · Long names', fork: _long),
  _State('component_info', 'Component · Info sheet (line chart page)', fork: _main, act: _info, entitlement: true),
  _State('component_info_radial', 'Component · Info sheet opened on the radial chart', fork: _main, act: _radialInfo),
  _State('bike_line_merged', 'Bike · Line chart, replaced tire merged into one column', bikeId: _tireBikeId),
  _State(
    'bike_histogram_merged',
    'Bike · Histogram, replaced tire merged (entitlement)',
    bikeId: _tireBikeId,
    act: _histogram,
    entitlement: true,
    activities: true,
  ),
  _State('bike_no_setups', 'Bike · No setups', bikeId: 'bike-4'),
  _State('bike_info', 'Bike · Info sheet (merged columns note)', bikeId: _tireBikeId, act: _info),
  _State(
    'de_component_line',
    'German · Component line chart, 320 px',
    fork: _main,
    widths: [_narrow],
    locale: Locale('de'),
  ),
  _State(
    'de_component_histogram_locked',
    'German · Histogram locked, 320 px',
    fork: _main,
    act: _histogram,
    activities: true,
    widths: [_narrow],
    locale: Locale('de'),
  ),
  _State(
    'de_component_long_names',
    'German · Long names, Last 3, 320 px',
    fork: _long,
    widths: [_narrow],
    locale: Locale('de'),
  ),
];

SetupActivityAnalysisService _activityService({required bool activities}) {
  final counts = activities ? Map<String, int>.unmodifiable(_activityCounts) : const <String, int>{};
  final service = _MockSetupActivityAnalysisService();
  when(() => service.hasAnyActivity).thenReturn(activities);
  when(() => service.setupActivityCounts).thenReturn(counts);
  when(() => service.setupActivityCountsLoaded).thenReturn(true);
  when(() => service.setupActivityCountsFailed).thenReturn(false);
  when(service.getSetupActivityCounts).thenAnswer((_) async => counts);
  return service;
}

const _shotKey = ValueKey('analysis-shot');

Widget _app(_World world, ThemeData theme, _State s, Locale locale) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AppSettings>.value(value: world.settings),
    ChangeNotifierProvider<AppRepository>.value(value: world.repository),
    ChangeNotifierProvider<SetupActivityAnalysisService>.value(value: _activityService(activities: s.activities)),
    ChangeNotifierProvider<SubscriptionService>.value(
      value: _MockSubscriptionService(hasStravaEntitlement: s.entitlement),
    ),
  ],
  child: RepaintBoundary(
    key: _shotKey,
    child: localizedTestApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      locale: locale,
      home: switch (s.fork) {
        final fork? => ComponentAnalysisPage(componentId: fork.id),
        null => BikeAnalysisPage(bikeId: s.bikeId!),
      },
    ),
  ),
);

/// Pumps a fresh page for [s] and drives it into its state.
Future<void> _pumpState(WidgetTester tester, _World world, ThemeData theme, _State s, double width) async {
  tester.view.physicalSize = Size(width, _viewHeight);
  await tester.pumpWidget(const SizedBox());
  world.settings.enableSetupBookmark = s.bookmarks;
  world.repository.session.clear();
  await tester.pumpWidget(_app(world, theme, s, s.locale));
  await _settle(tester);
  await s.act?.call(tester, lookupAppLocalizations(s.locale));
}

/// The page down to the end of its scrolling content.
Rect _contentRect(WidgetTester tester, double width) {
  final scroll = find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical);
  final content = find.descendant(of: scroll.first, matching: find.byType(Column)).first;
  final bottom = tester.getRect(content).bottom.clamp(200.0, _viewHeight);
  return Rect.fromLTWH(0, 0, width, bottom);
}

void main() {
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory output;
  late _World world;

  setUpAll(() async => output = await prepareGallery('setup_analysis'));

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
        for (final width in s.widths) {
          await _pumpState(tester, world, theme, s, width);
          final title = '${s.title} · ${width.round()} px';
          expect(tester.takeException(), isNull, reason: '"$title" overflows or throws');
          await session.add(
            '${s.slug}_${width.round()}',
            title,
            tester.renderObject(find.byKey(_shotKey)),
            crop: find.byType(BottomSheet).evaluate().isNotEmpty
                ? tester.getRect(find.byType(BottomSheet))
                : _contentRect(tester, width),
          );
        }
      }

      await tester.pumpWidget(const SizedBox());
      await session.finish();
    });
  }

  testWidgets('no state traps the user', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    final theme = galleryThemes.first.$2;
    final l10n = lookupAppLocalizations(const Locale('en'));

    _State state(String slug) => _states.firstWhere((s) => s.slug == slug);

    for (final width in [_narrow, _wide]) {
      // No columns: the Columns chip stays and brings the table and chart back.
      await _pumpState(tester, world, theme, state('component_no_columns'), width);
      expect(find.byType(SetupTable), findsNothing, reason: 'no columns at $width');
      await _openColumns(tester, l10n);
      await tester.tap(find.widgetWithText(FilterChip, 'myRebound'));
      await _settle(tester);
      await _closeSheet(tester);
      expect(find.byType(SetupTable), findsOneWidget, reason: 'no columns at $width: table not back');
      expect(find.byType(SetupChartSwitcher), findsOneWidget, reason: 'no columns at $width: chart not back');

      // Custom: the chip leaves it for a rule.
      await _pumpState(tester, world, theme, state('component_custom'), width);
      expect(find.text(l10n.setupQuickPickCustom), findsOneWidget, reason: 'custom at $width');
      await _pick(tester, l10n.setupQuickPickLast(3));
      expect(find.text(l10n.setupQuickPickCustom), findsNothing, reason: 'custom at $width: stays custom');

      // Locked histogram: says why and offers the plans; the other charts stay reachable.
      await _pumpState(tester, world, theme, state('component_histogram_locked'), width);
      expect(find.text(l10n.chartHistogramLockedTitle), findsOneWidget, reason: 'locked at $width');
      expect(find.text(l10n.viewPlans), findsOneWidget, reason: 'locked at $width: no way to the plans');
      expect(find.byType(SetupQuickPickChip), findsNothing, reason: 'histogram at $width shows quick picks');
      await _showChart(tester, l10n.chartSegmentLine);
      expect(find.byType(SetupQuickPickChip), findsOneWidget, reason: 'line at $width: quick picks not back');

      expect(tester.takeException(), isNull, reason: 'recovery at $width overflows or throws');
    }
  });
}
