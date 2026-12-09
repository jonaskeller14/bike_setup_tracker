import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/sheets/filter/filter_range_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../goldens/support/localized_test_app.dart';

double? identity(double? value, String unit) => value;

void main() {
  late NumericRange range;

  Future<void> pumpFilter(
    WidgetTester tester, {
    String unit = '°C',
    double min = -10,
    ({double max, double step}) track = (max: 40, step: 5),
    double? Function(double? value, String unit) fromBase = identity,
    double? Function(double? value, String unit) toBase = identity,
  }) => tester.pumpWidget(
    localizedTestApp(
      theme: materialAppTheme,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => UnitRangeFilter(
            label: 'Temperature',
            range: range,
            unit: unit,
            track: track,
            min: min,
            fromBase: fromBase,
            toBase: toBase,
            onChanged: (value) => setState(() => range = value),
          ),
        ),
      ),
    ),
  );

  RangeSlider slider(WidgetTester tester) => tester.widget(find.byType(RangeSlider));

  Future<void> release(WidgetTester tester, RangeValues values) async {
    slider(tester).onChangeEnd!(values);
    await tester.pump();
  }

  setUp(() => range = const NumericRange());

  testWidgets('an open range spans the whole track from a negative minimum', (tester) async {
    await pumpFilter(tester);

    expect(slider(tester).min, -10);
    expect(slider(tester).max, 40);
    expect(slider(tester).divisions, 10);
    expect(slider(tester).values, const RangeValues(-10, 40));
    expect(find.text('Any'), findsOneWidget);
  });

  testWidgets('maps a stored range below zero to the thumbs', (tester) async {
    range = const NumericRange(min: -5, max: 10);
    await pumpFilter(tester);

    expect(slider(tester).values, const RangeValues(-5, 10));
    expect(find.text('-5–10 °C'), findsOneWidget);
  });

  testWidgets('snaps a stored bound to the steps counted from the minimum', (tester) async {
    range = const NumericRange(min: -3.2, max: 99);
    await pumpFilter(tester, min: -12, track: (max: 38, step: 5));

    expect(slider(tester).values, const RangeValues(-2, 38));
    expect(find.text('-3.2–99 °C'), findsOneWidget);
  });

  testWidgets('either end of the track leaves that side open', (tester) async {
    await pumpFilter(tester);

    await release(tester, const RangeValues(-10, 20));
    expect(range, const NumericRange(max: 20));
    expect(find.text('≤ 20 °C'), findsOneWidget);

    await release(tester, const RangeValues(-5, 40));
    expect(range, const NumericRange(min: -5));
    expect(find.text('≥ -5 °C'), findsOneWidget);

    await release(tester, const RangeValues(-10, 40));
    expect(range, const NumericRange());
    expect(find.text('Any'), findsOneWidget);
  });

  testWidgets('works in the user\'s unit and stores the base unit', (tester) async {
    await pumpFilter(
      tester,
      unit: '°F',
      min: 10,
      track: (max: 110, step: 5),
      fromBase: ContextWeather.convertTemperatureFromCelsius,
      toBase: ContextWeather.convertTemperatureToCelsius,
    );

    await release(tester, const RangeValues(32, 110));
    expect(range.min, closeTo(0, 1e-9));
    expect(range.max, null);
    expect(find.text('≥ 32 °F'), findsOneWidget);
    expect(slider(tester).values, const RangeValues(30, 110));
  });
}
