import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/component_stats.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/display_data/component_stats_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../goldens/support/localized_test_app.dart';

void main() {
  late AppSettings appSettings;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings = AppSettings();
  });

  tearDown(() => appSettings.dispose());

  const stats = ComponentStats(
    distance: 123456789,
    elevationGain: 9876543,
    movingTime: Duration(hours: 12345, minutes: 59),
    elapsedTime: Duration(hours: 23456, minutes: 1),
    activityCount: 4321,
    kilojoules: 9876543,
  );

  Future<void> pumpCard(
    WidgetTester tester, {
    required double width,
    required double textScale,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = Size(width, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appSettings,
        child: localizedTestApp(
          theme: materialAppTheme,
          locale: locale,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: const Scaffold(body: ComponentStatsCard(componentStats: stats)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final textScale in [1.0, 1.3, 2.0]) {
    testWidgets('fits large values at 320 px in German with text scale $textScale', (tester) async {
      await pumpCard(tester, width: 320, textScale: textScale, locale: const Locale('de'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the stats row grows with the text scale', (tester) async {
    double pagerHeight() => tester.getSize(find.byType(PageView)).height;

    await pumpCard(tester, width: 360, textScale: 1);
    final normal = pagerHeight();
    await pumpCard(tester, width: 360, textScale: 1.3);
    expect(pagerHeight(), greaterThan(normal));
  });
}
