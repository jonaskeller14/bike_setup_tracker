import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/display_data/setup_chart_switcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/support/localized_test_app.dart';

void main() {
  Widget switcher({
    required SetupChartType selected,
    required ValueChanged<SetupChartType> onSelected,
    bool withHistogram = true,
    Locale locale = const Locale('en'),
  }) {
    return localizedTestApp(
      theme: materialAppTheme,
      locale: locale,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SetupChartSwitcher(
            selected: selected,
            onSelected: onSelected,
            line: (_) => const Text('line chart'),
            radial: (_) => const Text('radial chart'),
            histogram: withHistogram ? (_) => const Text('histogram chart') : null,
          ),
        ),
      ),
    );
  }

  testWidgets('shows only the selected chart and switches on tap', (tester) async {
    var selected = SetupChartType.line;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => switcher(
          selected: selected,
          onSelected: (type) => setState(() => selected = type),
        ),
      ),
    );

    expect(find.text('line chart'), findsOneWidget);
    expect(find.text('radial chart'), findsNothing);
    expect(find.text('histogram chart'), findsNothing);

    await tester.tap(find.text('Radial'));
    await tester.pumpAndSettle();
    expect(selected, SetupChartType.radial);
    expect(find.text('radial chart'), findsOneWidget);
    expect(find.text('line chart'), findsNothing);

    await tester.tap(find.text('Histogram'));
    await tester.pumpAndSettle();
    expect(find.text('histogram chart'), findsOneWidget);
  });

  testWidgets('offers no histogram segment without a histogram, and falls back to the line chart', (tester) async {
    await tester.pumpWidget(
      switcher(selected: SetupChartType.histogram, onSelected: (_) {}, withHistogram: false),
    );

    expect(find.text('Histogram'), findsNothing);
    expect(find.text('line chart'), findsOneWidget);
    final button = tester.widget<SegmentedButton<SetupChartType>>(find.byType(SegmentedButton<SetupChartType>));
    expect(button.selected, {SetupChartType.line});
  });

  test('a histogram choice is shown as the line chart while no histogram is offered', () {
    expect(SetupChartType.histogram.shown(hasHistogram: false), SetupChartType.line);
    expect(SetupChartType.histogram.shown(hasHistogram: true), SetupChartType.histogram);
    expect(SetupChartType.radial.shown(hasHistogram: false), SetupChartType.radial);
  });

  testWidgets('shows the segment icons on a narrow screen and fits the German labels', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      switcher(selected: SetupChartType.line, onSelected: (_) {}, locale: const Locale('de')),
    );

    expect(find.byIcon(Icons.show_chart), findsOneWidget);
    expect(find.byIcon(Icons.radar), findsOneWidget);
    expect(find.byIcon(Icons.bar_chart), findsOneWidget);
    expect(find.text('Histogramm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cross-fades to the new chart instead of swapping it in one frame', (tester) async {
    var selected = SetupChartType.line;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => switcher(
          selected: selected,
          onSelected: (type) => setState(() => selected = type),
        ),
      ),
    );

    await tester.tap(find.text('Radial'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('line chart'), findsOneWidget, reason: 'the old chart fades out');
    expect(find.text('radial chart'), findsOneWidget, reason: 'the new chart fades in');

    await tester.pumpAndSettle();
    expect(find.text('line chart'), findsNothing);
  });

  testWidgets('keeps the segmented button pinned while its chart scrolls by', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 300)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      localizedTestApp(
        theme: materialAppTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SetupChartSwitcher(
              selected: SetupChartType.line,
              onSelected: (_) {},
              line: (_) => const SizedBox(height: 1000, child: Text('line chart')),
              radial: (_) => const Text('radial chart'),
            ),
          ),
        ),
      ),
    );

    final button = find.byType(SegmentedButton<SetupChartType>);
    final top = tester.getTopLeft(button).dy;
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -400));
    await tester.pump();
    expect(tester.getTopLeft(button).dy, top);
  });
}
