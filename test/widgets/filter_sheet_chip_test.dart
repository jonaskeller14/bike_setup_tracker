import 'package:bike_setup_tracker/models/app_settings.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/context/weather_bounds.dart';
import 'package:bike_setup_tracker/models/filters/layer_filter.dart';
import 'package:bike_setup_tracker/models/filters/local_date_range.dart';
import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:bike_setup_tracker/models/filters/setup_filter.dart';
import 'package:bike_setup_tracker/models/filters/weather_filter.dart';
import 'package:bike_setup_tracker/models/strava/activity_bounds.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/repositories/filter_controller.dart';
import 'package:bike_setup_tracker/services/subscription_service.dart';
import 'package:bike_setup_tracker/theme.dart';
import 'package:bike_setup_tracker/widgets/chips/filter_sheet_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../goldens/support/localized_test_app.dart';

class MockAppRepository extends Mock implements AppRepository {}

class MockSubscriptionService extends Mock implements SubscriptionService {}

void main() {
  late MockAppRepository mockRepository;
  late FilterController filters;
  late MockSubscriptionService mockSubscription;
  late AppSettings appSettings;
  late Bike bike1;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockRepository = MockAppRepository();
    mockSubscription = MockSubscriptionService();
    appSettings = AppSettings();
    bike1 = Bike(id: 'b1', name: 'Bike 1', person: 'P1');

    // Defaults: no bike selected, no tags. Individual tests override as needed.
    filters = FilterController(onChanged: () {});
    when(() => mockRepository.filters).thenReturn(filters);
    when(() => mockRepository.bikes).thenReturn({'b1': bike1});
    when(() => mockRepository.activityBounds).thenReturn(ActivityBounds.empty);
    when(() => mockRepository.weatherBounds).thenReturn(WeatherBounds.empty);
    when(() => mockSubscription.hasStravaEntitlement).thenReturn(false);
  });

  void selectBike() => filters.toggleBike('b1');

  void selectTags(Set<String> tags) => filters.setup = filters.setup.copyWith(tags: tags);

  void hideLayers(Set<TimelineLayer> layers) => filters.layers = LayerFilter(hidden: layers);

  void setStravaActive(bool active) =>
      when(() => mockSubscription.hasStravaEntitlement).thenReturn(active);

  Widget createWidgetUnderTest(FilterSheetChip chip) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appSettings),
        ChangeNotifierProvider<AppRepository>.value(value: mockRepository),
        ChangeNotifierProvider<SubscriptionService>.value(value: mockSubscription),
      ],
      child: localizedTestApp(
        theme: materialAppTheme,
        home: Scaffold(body: chip),
      ),
    );
  }

  group('FilterSheetChip label — bike-only sheet', () {
    // A pure bike picker: no tag filter and no folded-in display sections.
    const bikeOnlyChip = FilterSheetChip.garageList;

    testWidgets('shows "All Bikes" when no bike is selected', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(bikeOnlyChip));

      expect(find.text('All Bikes'), findsOneWidget);
      expect(find.text('Filter'), findsNothing);
      expect(find.byIcon(Bike.iconData), findsOneWidget);
    });

    testWidgets('shows the bike name when a bike is selected', (tester) async {
      selectBike();
      await tester.pumpWidget(createWidgetUnderTest(bikeOnlyChip));

      expect(find.text('Bike 1'), findsOneWidget);
      expect(find.text('All Bikes'), findsNothing);
    });
  });

  group('FilterSheetChip label — sheet with extra sections (map case)', () {
    const mapChip = FilterSheetChip.map;
    setUp(() => setStravaActive(true));

    testWidgets('shows "Filter" instead of "All Bikes" when no bike selected', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(mapChip));

      expect(find.text('Filter'), findsOneWidget);
      expect(find.text('All Bikes'), findsNothing);
      expect(find.byIcon(Icons.filter_alt_outlined), findsOneWidget);
      expect(find.byIcon(Bike.iconData), findsNothing);
    });

    testWidgets('shows the bike name when a bike is selected', (tester) async {
      selectBike();
      await tester.pumpWidget(createWidgetUnderTest(mapChip));

      expect(find.text('Bike 1'), findsOneWidget);
      expect(find.text('All Bikes'), findsNothing);
    });
  });

  group('FilterSheetChip label — setup tag filter', () {
    const tagChip = FilterSheetChip.componentDetailsPage;
    setUp(() => appSettings.enableSetupTags = true);

    testWidgets('shows "Filter" when nothing is selected', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(tagChip));

      expect(find.text('Filter'), findsOneWidget);
      expect(find.text('All Bikes'), findsNothing);
      expect(find.byIcon(Icons.filter_alt_outlined), findsOneWidget);
    });

    testWidgets('shows tag count only when tags but no bike are selected', (tester) async {
      selectTags({'t1', 't2'});
      await tester.pumpWidget(createWidgetUnderTest(tagChip));

      expect(find.text('2 Tags'), findsOneWidget);
    });

    testWidgets('shows singular "Tag" for a single tag', (tester) async {
      selectTags({'t1'});
      await tester.pumpWidget(createWidgetUnderTest(tagChip));

      expect(find.text('1 Tag'), findsOneWidget);
    });

    testWidgets('combines bike name and tag count', (tester) async {
      selectBike();
      selectTags({'t1', 't2'});
      await tester.pumpWidget(createWidgetUnderTest(tagChip));

      expect(find.text('Bike 1 + 2 Tags'), findsOneWidget);
    });

    testWidgets('shows the bike name alone when only a bike is selected', (tester) async {
      selectBike();
      await tester.pumpWidget(createWidgetUnderTest(tagChip));

      expect(find.text('Bike 1'), findsOneWidget);
    });
  });

  group('FilterSheetChip label — setup bookmark filter', () {
    const bookmarkChip = FilterSheetChip.componentDetailsPage;
    setUp(() => appSettings.enableSetupBookmark = true);

    void filterBookmarked() => filters.setup = filters.setup.copyWith(bookmarkedOnly: true);

    testWidgets('shows "Bookmarked" when only bookmarked setups are shown', (tester) async {
      filterBookmarked();
      await tester.pumpWidget(createWidgetUnderTest(bookmarkChip));

      expect(find.text('Bookmarked'), findsOneWidget);
    });

    testWidgets('combines bike name, bookmark and tag count', (tester) async {
      appSettings.enableSetupTags = true;
      selectBike();
      selectTags({'t1'});
      filterBookmarked();
      await tester.pumpWidget(createWidgetUnderTest(bookmarkChip));

      expect(find.text('Bike 1 + Bookmarked + 1 Tag'), findsOneWidget);
    });

    testWidgets('ignores the bookmark filter while the feature is off', (tester) async {
      appSettings.enableSetupBookmark = false;
      filterBookmarked();
      await tester.pumpWidget(createWidgetUnderTest(bookmarkChip));

      expect(find.text('All Bikes'), findsOneWidget);
      expect(find.text('Bookmarked'), findsNothing);
    });
  });

  group('FilterSheetChip label — date range filter', () {
    setUp(() => appSettings.enableAdvancedFilters = true);

    void selectDays() =>
        filters.dateRange = LocalDateRange(start: DateTime(2024, 5, 10), end: DateTime(2024, 5, 12));

    testWidgets('shows the range in the user\'s date format', (tester) async {
      appSettings.dateFormat = 'dd.MM.yyyy';
      selectDays();
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.setupList));

      expect(find.text('10.05.2024 – 12.05.2024'), findsOneWidget);
    });

    testWidgets('combines bike name, date range and tag count', (tester) async {
      appSettings.enableSetupTags = true;
      selectBike();
      selectDays();
      selectTags({'t1'});
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.componentDetailsPage));

      expect(find.text('Bike 1 + 2024-05-10 – 2024-05-12 + 1 Tag'), findsOneWidget);
    });

    testWidgets('ignores the range while advanced filters are off', (tester) async {
      appSettings.enableAdvancedFilters = false;
      selectDays();
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.componentDetailsPage));

      expect(find.text('All Bikes'), findsOneWidget);
    });

    testWidgets('ignores the range on a page without a date range section', (tester) async {
      selectDays();
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.taskList));

      expect(find.text('Filter'), findsOneWidget);
    });

    testWidgets('a long label ellipsizes on a narrow screen', (tester) async {
      await tester.binding.setSurfaceSize(const Size(280, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      appSettings.enableSetupTags = true;
      selectBike();
      selectDays();
      selectTags({'t1', 't2'});
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.setupList));

      expect(tester.takeException(), null);
      expect(find.text('Bike 1 + 2024-05-10 – 2024-05-12 + 2 Tags'), findsOneWidget);
    });

    testWidgets('resetting clears the range', (tester) async {
      selectDays();
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.map));

      tester.widget<FilterChip>(find.byType(FilterChip)).onDeleted!();
      await tester.pumpAndSettle();

      expect(filters.dateRange, null);
    });
  });

  group('FilterSheetChip label — weather filter', () {
    setUp(() => appSettings.enableAdvancedFilters = true);

    testWidgets('shows one label per weather criterion and resets them', (tester) async {
      selectBike();
      filters.weather = const WeatherFilter(
        hiddenConditions: {Condition.dry, Condition.moist},
        temperature: NumericRange(min: 5, max: 20),
      );
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.calendar));

      expect(find.text('Bike 1 + 5–20 °C + 2 Conditions'), findsOneWidget);

      tester.widget<FilterChip>(find.byType(FilterChip)).onDeleted!();
      await tester.pumpAndSettle();
      expect(filters.weather, const WeatherFilter());
    });

    testWidgets('ignores the weather criteria while advanced filters are off', (tester) async {
      appSettings.enableAdvancedFilters = false;
      appSettings.enableSetupTags = true;
      filters.weather = const WeatherFilter(hiddenConditions: {Condition.dry});
      await tester.pumpWidget(createWidgetUnderTest(FilterSheetChip.bikeDetailsPage));

      expect(find.text('Filter'), findsOneWidget);
    });
  });

  group('FilterSheetChip — map filter delegation', () {
    const mapChip = FilterSheetChip.map;

    setUp(() {
      setStravaActive(true);
      appSettings.enableSetupTags = true;
      appSettings.enableSetupBookmark = true;
    });

    testWidgets('reports a hidden layer as an active filter', (tester) async {
      hideLayers({TimelineLayer.setups});
      await tester.pumpWidget(createWidgetUnderTest(mapChip));

      expect(find.text('1 Filter'), findsOneWidget);
    });

    testWidgets('ignores hidden layers while no layer section is offered', (tester) async {
      setStravaActive(false);
      hideLayers({TimelineLayer.setups});
      await tester.pumpWidget(createWidgetUnderTest(mapChip));

      expect(find.text('Filter'), findsOneWidget);
      expect(find.text('1 Filter'), findsNothing);
    });

    testWidgets('offers the feedback layer without Strava while Feedback is on', (tester) async {
      setStravaActive(false);
      appSettings.enableRating = true;
      hideLayers({TimelineLayer.feedback});
      await tester.pumpWidget(createWidgetUnderTest(mapChip));

      expect(find.text('1 Filter'), findsOneWidget);
    });

    testWidgets('ignores a hidden layer the map does not show', (tester) async {
      hideLayers({TimelineLayer.tasks, TimelineLayer.installations});
      await tester.pumpWidget(createWidgetUnderTest(mapChip));

      expect(find.text('Filter'), findsOneWidget);
      expect(find.text('1 Filter'), findsNothing);
    });

    testWidgets('resetting clears the bike, tags, bookmark and hidden map layers', (tester) async {
      selectBike();
      selectTags({'t1'});
      filters.setup = filters.setup.copyWith(bookmarkedOnly: true);
      hideLayers({TimelineLayer.setups, TimelineLayer.activities, TimelineLayer.tasks});
      await tester.pumpWidget(createWidgetUnderTest(mapChip));

      tester.widget<FilterChip>(find.byType(FilterChip)).onDeleted!();
      await tester.pumpAndSettle();

      expect(filters.bikeId, null);
      expect(filters.setup, const SetupFilter());
      // The timeline-only layer keeps its state.
      expect(filters.layers, const LayerFilter(hidden: {TimelineLayer.tasks}));
    });
  });

  group('FilterSheetChip — timeline layers', () {
    const timelineChip = FilterSheetChip.setupList;
    setUp(() => appSettings.enableTask = true);

    testWidgets('reports a hidden layer as an active filter', (tester) async {
      hideLayers({TimelineLayer.tasks});
      await tester.pumpWidget(createWidgetUnderTest(timelineChip));

      expect(find.text('1 Filter'), findsOneWidget);
    });

    testWidgets('ignores a hidden layer whose feature is off', (tester) async {
      hideLayers({TimelineLayer.installations, TimelineLayer.feedback, TimelineLayer.activities});
      await tester.pumpWidget(createWidgetUnderTest(timelineChip));

      expect(find.text('Filter'), findsOneWidget);
      expect(find.text('1 Filter'), findsNothing);
    });

    testWidgets('resetting shows every layer again', (tester) async {
      hideLayers({TimelineLayer.setups, TimelineLayer.tasks, TimelineLayer.installations});
      await tester.pumpWidget(createWidgetUnderTest(timelineChip));

      tester.widget<FilterChip>(find.byType(FilterChip)).onDeleted!();
      await tester.pumpAndSettle();

      expect(filters.layers, const LayerFilter());
    });
  });

  group('FilterSheetChip — filter sheet', () {
    setUp(() {
      when(() => mockRepository.setupTags).thenReturn({'race'});
      when(() => mockRepository.taskRuleTags).thenReturn({'service'});
    });

    Future<void> openSheet(WidgetTester tester, FilterSheetChip chip) async {
      await tester.pumpWidget(createWidgetUnderTest(chip));
      await tester.tap(find.byType(FilterChip));
      await tester.pumpAndSettle();
    }

    testWidgets('offers the enabled sections of the timeline preset', (tester) async {
      appSettings.enableSetupTags = true;
      appSettings.enableTask = true;
      await openSheet(tester, FilterSheetChip.setupList);

      expect(find.text('Bike'), findsOneWidget);
      expect(find.text('Setup Tags'), findsOneWidget);
      expect(find.text('race'), findsOneWidget);
      expect(find.text('Visibility'), findsOneWidget);
      expect(find.text('Tasks'), findsOneWidget);
      expect(find.text('Installations'), findsNothing);
      expect(find.text('Task Priority'), findsNothing);
    });

    testWidgets('titles the setup section "Setups" once bookmarks are on', (tester) async {
      appSettings.enableSetupBookmark = true;
      await openSheet(tester, FilterSheetChip.bikeDetailsPage);

      expect(find.text('Setups'), findsOneWidget);
      expect(find.text('Bookmarked'), findsOneWidget);
      expect(find.text('race'), findsNothing);
      expect(find.text('Bike'), findsNothing);
    });

    testWidgets('offers the task sections of the task preset', (tester) async {
      appSettings.enableTaskTags = true;
      await openSheet(tester, FilterSheetChip.taskList);

      expect(find.text('Task Priority'), findsOneWidget);
      expect(find.text('Task Tags'), findsOneWidget);
      expect(find.text('service'), findsOneWidget);
      expect(find.text('Visibility'), findsNothing);
    });

    testWidgets('labels the map activity layer with the Strava name', (tester) async {
      when(() => mockSubscription.hasStravaEntitlement).thenReturn(true);
      await openSheet(tester, FilterSheetChip.map);

      expect(find.text('Strava Activities'), findsOneWidget);
      expect(find.text('Tasks'), findsNothing);
    });

    testWidgets('offers the date range on the pages that show timeline entries', (tester) async {
      appSettings.enableAdvancedFilters = true;
      for (final chip in [
        FilterSheetChip.setupList,
        FilterSheetChip.map,
        FilterSheetChip.calendar,
        FilterSheetChip.componentDetailsPage,
      ]) {
        await openSheet(tester, chip);
        expect(find.text('Any date'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('does not offer the date range on the other pages', (tester) async {
      appSettings.enableAdvancedFilters = true;
      appSettings.enableSetupBookmark = true;
      for (final chip in [FilterSheetChip.garageList, FilterSheetChip.taskList, FilterSheetChip.bikeDetailsPage]) {
        await openSheet(tester, chip);
        expect(find.text('Filter'), findsWidgets);
        expect(find.text('Any date'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('offers the activity ranges while Strava is active', (tester) async {
      appSettings.enableAdvancedFilters = true;
      when(() => mockSubscription.hasStravaEntitlement).thenReturn(true);
      await openSheet(tester, FilterSheetChip.setupList);

      expect(find.text('Distance'), findsOneWidget);
      expect(find.text('Elevation Gain'), findsOneWidget);
    });

    testWidgets('hides the date and activity ranges while advanced filters are off', (tester) async {
      when(() => mockSubscription.hasStravaEntitlement).thenReturn(true);
      await openSheet(tester, FilterSheetChip.setupList);

      expect(find.text('Visibility'), findsOneWidget);
      expect(find.text('Any date'), findsNothing);
      expect(find.text('Distance'), findsNothing);
    });

    testWidgets('hides the activity ranges while Strava is not active', (tester) async {
      appSettings.enableAdvancedFilters = true;
      appSettings.enableTask = true;
      await openSheet(tester, FilterSheetChip.setupList);

      expect(find.text('Visibility'), findsOneWidget);
      expect(find.text('Distance'), findsNothing);
      expect(find.text('Elevation Gain'), findsNothing);
    });

    testWidgets('offers the weather criteria on every page that shows setups or feedbacks', (tester) async {
      appSettings.enableAdvancedFilters = true;
      for (final chip in [
        FilterSheetChip.setupList,
        FilterSheetChip.map,
        FilterSheetChip.calendar,
        FilterSheetChip.componentDetailsPage,
        FilterSheetChip.bikeDetailsPage,
      ]) {
        await openSheet(tester, chip);
        expect(find.text('Weather'), findsOneWidget);
        expect(find.text('Temperature'), findsOneWidget);
        expect(find.text('Precipitation'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('hides the weather criteria while advanced filters are off and on the other pages', (tester) async {
      appSettings.enableSetupTags = true;
      await openSheet(tester, FilterSheetChip.setupList);
      expect(find.text('Weather'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());

      appSettings.enableAdvancedFilters = true;
      for (final chip in [FilterSheetChip.garageList, FilterSheetChip.taskList, FilterSheetChip.personList]) {
        await openSheet(tester, chip);
        expect(find.text('Weather'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('a long-press isolates a layer', (tester) async {
      appSettings.enableTask = true;
      appSettings.enableInstallationTimeline = true;
      await openSheet(tester, FilterSheetChip.setupList);

      await tester.longPress(find.text('Tasks'));
      await tester.pumpAndSettle();

      expect(filters.layers, const LayerFilter(hidden: {TimelineLayer.setups, TimelineLayer.installations}));
    });
  });
}
