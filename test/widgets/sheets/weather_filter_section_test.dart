import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/context/weather_bounds.dart';
import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:bike_setup_tracker/models/filters/weather_filter.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/repositories/filter_controller.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/sheets/filter/weather_filter_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../goldens/support/localized_test_app.dart';

/// Notifies like the real repository, so the section rebuilds on a filter change.
class _FakeAppRepository extends ChangeNotifier implements AppRepository {
  @override
  late final FilterController filters = FilterController(onChanged: notifyListeners);

  @override
  WeatherBounds weatherBounds = WeatherBounds.empty;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeAppRepository repository;
  late FilterController filters;
  late AppSettings settings;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repository = _FakeAppRepository();
    filters = repository.filters;
    settings = AppSettings();
  });

  tearDown(() {
    settings.dispose();
    repository.dispose();
  });

  Future<void> pumpSection(WidgetTester tester, {ThemeData? theme, Locale locale = const Locale('en')}) =>
      tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider<AppRepository>.value(value: repository),
          ],
          child: localizedTestApp(
            theme: theme ?? materialAppTheme,
            locale: locale,
            home: const Scaffold(body: SingleChildScrollView(child: WeatherFilterSection())),
          ),
        ),
      );

  RangeSlider temperatureSlider(WidgetTester tester) => tester.widget(find.byType(RangeSlider).first);
  RangeSlider precipitationSlider(WidgetTester tester) => tester.widget(find.byType(RangeSlider).last);

  Future<void> release(WidgetTester tester, RangeSlider slider, RangeValues values) async {
    slider.onChangeEnd!(values);
    await tester.pump();
  }

  testWidgets('offers every condition and weather type, and open ranges over the fallback tracks', (tester) async {
    await pumpSection(tester);

    expect(find.text('Weather'), findsOneWidget);
    for (final label in ['Dry', 'Moist', 'Wet', 'Muddy', 'Clear', 'Cloudy', 'Fog', 'Rain', 'Snow', 'Thunderstorm']) {
      expect(find.widgetWithText(FilterChip, label), findsOneWidget, reason: label);
    }
    expect(find.text('Any'), findsNWidgets(2));
    expect(temperatureSlider(tester).min, -10);
    expect(temperatureSlider(tester).values, const RangeValues(-10, 40));
    expect(precipitationSlider(tester).values, const RangeValues(0, 50));
  });

  bool chipSelected(WidgetTester tester, String label) =>
      tester.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;

  testWidgets('starts with every chip selected and hides a deselected one', (tester) async {
    await pumpSection(tester);

    for (final label in ['Dry', 'Wet', 'Rain', 'Snow']) {
      expect(chipSelected(tester, label), true, reason: label);
    }

    for (final label in ['Wet', 'Muddy', 'Snow']) {
      await tester.tap(find.widgetWithText(FilterChip, label));
      await tester.pump();
    }
    expect(
      filters.weather,
      const WeatherFilter(hiddenConditions: {Condition.wet, Condition.muddy}, hiddenTypes: {WeatherType.snow}),
    );
    expect(chipSelected(tester, 'Wet'), false);

    await tester.tap(find.widgetWithText(FilterChip, 'Wet'));
    await tester.pump();
    expect(filters.weather.hiddenConditions, {Condition.muddy});
  });

  testWidgets('a long-press shows only that option, a second one shows all again', (tester) async {
    await pumpSection(tester);

    await tester.longPress(find.widgetWithText(FilterChip, 'Wet'));
    await tester.pump();
    expect(filters.weather.hiddenConditions, {Condition.dry, Condition.moist, Condition.muddy});

    await tester.longPress(find.widgetWithText(FilterChip, 'Rain'));
    await tester.pump();
    expect(filters.weather.hiddenTypes, WeatherType.values.toSet()..remove(WeatherType.rain));

    await tester.longPress(find.widgetWithText(FilterChip, 'Wet'));
    await tester.pump();
    expect(filters.weather.hiddenConditions, isEmpty);
    expect(filters.weather.isActive, true);
  });

  testWidgets('the tracks cover the recorded weather, below zero too', (tester) async {
    repository.weatherBounds = const WeatherBounds(minTemperature: -13.4, maxTemperature: 27.8, maxPrecipitation: 18.3);
    await pumpSection(tester);

    expect(temperatureSlider(tester).values, const RangeValues(-14, 28));
    expect(precipitationSlider(tester).values.end, closeTo(18.5, 1e-9));

    await release(tester, temperatureSlider(tester), const RangeValues(-14, 4));
    expect(filters.weather.temperature, const NumericRange(max: 4));
    expect(find.text('≤ 4 °C'), findsOneWidget);
  });

  testWidgets('works in °F and inches and stores °C and mm', (tester) async {
    settings.temperatureUnit = '°F';
    settings.precipitationUnit = 'in';
    await pumpSection(tester);

    expect(temperatureSlider(tester).min, 10);
    expect(temperatureSlider(tester).max, 105);

    await release(tester, temperatureSlider(tester), const RangeValues(30, 105));
    expect(filters.weather.temperature.min, closeTo(-1.1111, 1e-3));
    expect(filters.weather.temperature.max, null);
    expect(find.text('≥ 30 °F'), findsOneWidget);
  });

  for (final theme in [materialAppTheme, materialAppDarkTheme]) {
    for (final locale in const [Locale('de'), Locale('fr')]) {
      testWidgets('fits 320 px with every criterion set (${theme.brightness.name}, $locale)', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        filters.weather = const WeatherFilter(
          hiddenConditions: {Condition.moist, Condition.muddy},
          hiddenTypes: {WeatherType.thunderstorm, WeatherType.drizzle},
          temperature: NumericRange(min: -7.5, max: 12.3),
          precipitation: NumericRange(min: 1.2, max: 33.3),
        );

        await pumpSection(tester, theme: theme, locale: locale);

        expect(tester.takeException(), null);
      });
    }
  }
}
