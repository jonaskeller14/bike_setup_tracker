// Renders every state of WeatherFilterSection to PNGs in
// build/gallery/weather_filter_section/ (git-ignored), for a quick visual check
// after changing it. Skipped by default (see dart_test.yaml); run it on demand
// with:
//
//   flutter test test/gallery/weather_filter_section_gallery_test.dart --run-skipped
//
// overview_light.png and overview_dark.png hold everything on one page; each
// state is also written on its own.
//
// The section holds no user-entered names: every chip label, unit and "Any"
// comes from the UI. The titles name the stored criteria and the recorded
// weather that sizes the slider tracks.
//
// Besides the pictures, the second test checks that no state traps the user:
// every criterion can be cleared again through the chips and sliders.
@Tags(['gallery'])
library;

import 'dart:io';

import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/context/weather_bounds.dart';
import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:bike_setup_tracker/models/filters/weather_filter.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/repositories/filter_controller.dart';
import 'package:bike_setup_tracker/widgets/sheets/filter/weather_filter_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/support/localized_test_app.dart';
import 'gallery_harness.dart';

/// Notifies like the real repository, so the section rebuilds on a filter change.
class _FakeAppRepository extends ChangeNotifier implements AppRepository {
  @override
  late final FilterController filters = FilterController(onChanged: notifyListeners);

  @override
  WeatherBounds weatherBounds = WeatherBounds.empty;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _recordedBelowZero = WeatherBounds(minTemperature: -13.4, maxTemperature: 27.8, maxPrecipitation: 18.3);

const _everything = WeatherFilter(
  hiddenConditions: {Condition.moist, Condition.muddy},
  hiddenTypes: {WeatherType.drizzle, WeatherType.thunderstorm},
  temperature: NumericRange(min: -7.5, max: 12.3),
  precipitation: NumericRange(min: 1.2, max: 13.3),
);

class _Case {
  final String slug;
  final String title;
  final WeatherFilter filter;
  final WeatherBounds bounds;
  final String temperatureUnit;
  final String precipitationUnit;
  final Locale locale;
  final double width;
  final double textScale;

  /// Thumbs of the temperature slider while it is being dragged.
  final RangeValues? dragging;

  const _Case(
    this.slug,
    this.title, {
    this.filter = const WeatherFilter(),
    this.bounds = _recordedBelowZero,
    this.temperatureUnit = '°C',
    this.precipitationUnit = 'mm',
    this.locale = const Locale('en'),
    this.width = 400,
    this.textScale = 1,
    this.dragging,
  });
}

const _cases = [
  _Case(
    'empty-no-data',
    'Nothing set · no recorded weather (fallback tracks −10…40 °C, 0…50 mm)',
    bounds: WeatherBounds.empty,
  ),
  _Case('empty-recorded', 'Nothing set · recorded −13.4…27.8 °C, ≤ 18.3 mm'),
  _Case(
    'one-condition',
    'Only Wet shown',
    filter: WeatherFilter(hiddenConditions: {Condition.dry, Condition.moist, Condition.muddy}),
  ),
  _Case(
    'chips',
    'Several conditions and weather types hidden',
    filter: WeatherFilter(
      hiddenConditions: {Condition.wet, Condition.muddy},
      hiddenTypes: {WeatherType.rain, WeatherType.snow, WeatherType.fog},
    ),
  ),
  _Case('everything', 'Every criterion set', filter: _everything),
  _Case(
    'temperature-max-below-zero',
    'Temperature ≤ −2 °C only',
    filter: WeatherFilter(temperature: NumericRange(max: -2)),
  ),
  _Case('temperature-min', 'Temperature ≥ 15 °C only', filter: WeatherFilter(temperature: NumericRange(min: 15))),
  _Case('precipitation-min', 'Precipitation ≥ 5 mm only', filter: WeatherFilter(precipitation: NumericRange(min: 5))),
  _Case(
    'beyond-track',
    'Stored bounds beyond the recorded track (thumbs at the end, labels exact)',
    filter: WeatherFilter(
      temperature: NumericRange(max: 35),
      precipitation: NumericRange(min: 40),
    ),
    bounds: WeatherBounds(minTemperature: 2, maxTemperature: 20, maxPrecipitation: 10),
  ),
  _Case(
    'only-precipitation-recorded',
    'Only precipitation recorded (temperature falls back)',
    bounds: WeatherBounds(maxPrecipitation: 4),
  ),
  _Case(
    'one-temperature',
    'One recorded temperature (12.5 °C) · shortest temperature track',
    bounds: WeatherBounds(minTemperature: 12.5, maxTemperature: 12.5, maxPrecipitation: 0),
  ),
  _Case(
    'imperial',
    'Imperial (°F, in) · every criterion set',
    filter: _everything,
    temperatureUnit: '°F',
    precipitationUnit: 'in',
  ),
  _Case('kelvin', 'Kelvin · every criterion set', filter: _everything, temperatureUnit: 'K'),
  _Case(
    'dragging',
    'Mid-drag preview of the temperature slider',
    filter: WeatherFilter(temperature: NumericRange(min: 0)),
    dragging: RangeValues(-6, 10),
  ),
  _Case('de-320', '320 px · German · every criterion', filter: _everything, locale: Locale('de'), width: 320),
  _Case('fr-320', '320 px · French · every criterion', filter: _everything, locale: Locale('fr'), width: 320),
  _Case('es-320', '320 px · Spanish · every criterion', filter: _everything, locale: Locale('es'), width: 320),
  _Case('it-320', '320 px · Italian · every criterion', filter: _everything, locale: Locale('it'), width: 320),
  _Case('pt-320', '320 px · Portuguese · every criterion', filter: _everything, locale: Locale('pt'), width: 320),
  _Case(
    'text-scale-1.5',
    '320 px · German · text scale 1.5',
    filter: _everything,
    locale: Locale('de'),
    width: 320,
    textScale: 1.5,
  ),
  _Case('text-scale-2', '360 px · text scale 2.0', filter: _everything, width: 360, textScale: 2),
];

const _cellHeight = 1400.0;

void main() {
  late Directory output;

  setUpAll(() async => output = await prepareGallery('weather_filter_section'));

  for (final (name, theme, background, textColor) in galleryThemes) {
    testWidgets('renders the $name gallery', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      final session = GallerySession(tester, output, themeName: name, background: background, textColor: textColor);

      for (final (index, c) in _cases.indexed) {
        final key = ValueKey(index);
        tester.view.physicalSize = Size(c.width, _cellHeight);
        final (app, _, _) = await _pumpCase(tester, theme, c, key);
        if (c.dragging case final dragging?) {
          tester.widget<RangeSlider>(find.byType(RangeSlider).first).onChanged!(dragging);
          await tester.pumpAndSettle();
        }
        await session.add(
          c.slug,
          c.title,
          tester.renderObject(find.byKey(key)),
          crop: tester.getRect(find.byType(WeatherFilterSection)).inflate(8).intersect(Offset.zero & app),
        );
      }

      await session.finish();
    });
  }

  testWidgets('every criterion of every state can be cleared through the UI', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;

    for (final (index, c) in _cases.indexed) {
      tester.view.physicalSize = Size(c.width, _cellHeight);
      final (_, repository, _) = await _pumpCase(tester, galleryThemes.first.$2, c, ValueKey(index));

      // One chip at a time: each tap rebuilds the section with the new criteria.
      while (true) {
        final hidden = find.byWidgetPredicate((w) => w is FilterChip && !w.selected);
        if (hidden.evaluate().isEmpty) break;
        await tester.tap(hidden.first);
        await tester.pump();
      }
      for (var i = 0; i < 2; i++) {
        final slider = tester.widget<RangeSlider>(find.byType(RangeSlider).at(i));
        slider.onChangeEnd!(RangeValues(slider.min, slider.max));
        await tester.pump();
      }

      expect(repository.filters.weather, const WeatherFilter(), reason: '"${c.title}" cannot be cleared');
      expect(find.text(_anyLabel(c.locale)), findsNWidgets(2), reason: c.title);
    }
  });
}

String _anyLabel(Locale locale) => switch (locale.languageCode) {
  'de' => 'Beliebig',
  'fr' => 'Indifférent',
  'es' => 'Cualquiera',
  'it' => 'Qualsiasi',
  'pt' => 'Qualquer',
  _ => 'Any',
};

/// Pumps [c] and returns the logical screen size with the fakes it uses.
Future<(Size, _FakeAppRepository, AppSettings)> _pumpCase(
  WidgetTester tester,
  ThemeData theme,
  _Case c,
  Key key,
) async {
  SharedPreferences.setMockInitialValues({});
  final repository = _FakeAppRepository()..weatherBounds = c.bounds;
  repository.filters.weather = c.filter;
  final settings = AppSettings()
    ..temperatureUnit = c.temperatureUnit
    ..precipitationUnit = c.precipitationUnit;

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppSettings>.value(value: settings),
        ChangeNotifierProvider<AppRepository>.value(value: repository),
      ],
      child: RepaintBoundary(
        key: key,
        child: localizedTestApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          locale: c.locale,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(c.textScale)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: WeatherFilterSection(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (Size(c.width, _cellHeight), repository, settings);
}
