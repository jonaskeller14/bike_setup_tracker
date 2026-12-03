import 'dart:convert';

import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/filters/activity_filter.dart';
import 'package:bike_setup_tracker/models/filters/layer_filter.dart';
import 'package:bike_setup_tracker/models/filters/local_date_range.dart';
import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:bike_setup_tracker/models/filters/setup_filter.dart';
import 'package:bike_setup_tracker/models/filters/task_rule_filter.dart';
import 'package:bike_setup_tracker/models/filters/weather_filter.dart';
import 'package:bike_setup_tracker/models/strava/strava_activity_query.dart';
import 'package:bike_setup_tracker/models/task/task_rule.dart';
import 'package:bike_setup_tracker/repositories/filter_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FilterController filters;
  late int changes;

  setUp(() {
    changes = 0;
    filters = FilterController(onChanged: () => changes++);
  });

  test("starts without any criteria", () {
    expect(filters.bikeId, null);
    expect(filters.dateRange, null);
    expect(filters.setup, const SetupFilter());
    expect(filters.taskRule, TaskRuleFilter());
    expect(filters.layers, const LayerFilter());
    expect(filters.activity, const ActivityFilter());
    expect(filters.weather, const WeatherFilter());
  });

  group("toggleBike", () {
    test("selects a bike", () {
      filters.toggleBike("b1");
      expect(filters.bikeId, "b1");
      expect(changes, 1);
    });

    test("switches straight to another bike", () {
      filters.toggleBike("b1");
      filters.toggleBike("b2");
      expect(filters.bikeId, "b2");
      expect(changes, 2);
    });

    test("tapping the selected bike again clears the selection", () {
      filters.toggleBike("b1");
      filters.toggleBike("b1");
      expect(filters.bikeId, null);
      expect(changes, 2);
    });

    test("null clears the selection", () {
      filters.toggleBike("b1");
      filters.toggleBike(null);
      expect(filters.bikeId, null);
      expect(changes, 2);
    });

    test("null without a selection does not fire", () {
      filters.toggleBike(null);
      expect(changes, 0);
    });
  });

  group("setters", () {
    test("setup fires once per actual change", () {
      filters.setup = const SetupFilter(tags: {"race"});
      expect(filters.setup, const SetupFilter(tags: {"race"}));
      expect(changes, 1);

      // An equal value that is not the same instance.
      filters.setup = SetupFilter(tags: {"race"}.toSet());
      expect(changes, 1);
    });

    test("taskRule fires once per actual change", () {
      filters.taskRule = TaskRuleFilter(priorities: const {TaskPriority.high});
      expect(filters.taskRule.priorities, {TaskPriority.high});
      expect(changes, 1);

      filters.taskRule = TaskRuleFilter(priorities: const {TaskPriority.high});
      expect(changes, 1);
    });

    test("layers fires once per actual change", () {
      filters.layers = const LayerFilter(hidden: {TimelineLayer.tasks});
      expect(filters.layers.shows(TimelineLayer.tasks), false);
      expect(changes, 1);

      filters.layers = LayerFilter(hidden: {TimelineLayer.tasks}.toSet());
      expect(changes, 1);
    });

    test("activity fires once per actual change", () {
      filters.activity = const ActivityFilter(distance: NumericRange(min: 10000));
      expect(filters.activity.distance, const NumericRange(min: 10000));
      expect(changes, 1);

      // An equal value that is not the same instance.
      filters.activity = ActivityFilter(distance: NumericRange(min: [10000.0].first));
      expect(changes, 1);

      filters.activity = filters.activity.copyWith(elevationGain: const NumericRange(max: 500));
      expect(changes, 2);
    });

    test("weather fires once per actual change", () {
      filters.weather = const WeatherFilter(hiddenConditions: {Condition.wet});
      expect(filters.weather.hiddenConditions, {Condition.wet});
      expect(changes, 1);

      // An equal value that is not the same instance.
      filters.weather = WeatherFilter(hiddenConditions: {Condition.wet}.toSet());
      expect(changes, 1);

      filters.weather = filters.weather.copyWith(temperature: const NumericRange(max: 0));
      expect(changes, 2);
    });

    test("dateRange fires once per actual change, also when it is cleared", () {
      filters.dateRange = LocalDateRange(start: DateTime(2024, 5, 10), end: DateTime(2024, 5, 12));
      expect(filters.dateRange, LocalDateRange(start: DateTime(2024, 5, 10), end: DateTime(2024, 5, 12)));
      expect(changes, 1);

      // An equal value that is not the same instance.
      filters.dateRange = LocalDateRange(start: DateTime(2024, 5, 10, 8), end: DateTime(2024, 5, 12, 20));
      expect(changes, 1);

      filters.dateRange = null;
      expect(filters.dateRange, null);
      expect(changes, 2);
    });

    test("equal default values do not fire", () {
      filters.dateRange = null;
      filters.setup = const SetupFilter();
      filters.taskRule = TaskRuleFilter();
      filters.layers = const LayerFilter();
      filters.activity = const ActivityFilter();
      filters.weather = const WeatherFilter();
      expect(changes, 0);
    });
  });

  group("batch", () {
    test("fires once after several changes", () {
      filters.batch(() {
        filters.toggleBike("b1");
        filters.setup = const SetupFilter(tags: {"race"});
        expect(changes, 0);
        filters.activity = const ActivityFilter(distance: NumericRange(min: 10000));
        filters.weather = const WeatherFilter(hiddenConditions: {Condition.wet});
      });
      expect(filters.bikeId, "b1");
      expect(filters.setup, const SetupFilter(tags: {"race"}));
      expect(filters.activity.distance, const NumericRange(min: 10000));
      expect(filters.weather, const WeatherFilter(hiddenConditions: {Condition.wet}));
      expect(changes, 1);
    });

    test("does not fire without a change", () {
      filters.batch(() {
        filters.toggleBike(null);
        filters.setup = const SetupFilter();
      });
      expect(changes, 0);
    });

    test("a nested batch fires once, when the outer one ends", () {
      filters.batch(() {
        filters.batch(() => filters.toggleBike("b1"));
        expect(changes, 0);
        filters.setup = const SetupFilter(tags: {"race"});
      });
      expect(changes, 1);
    });

    test("still fires for the changes made before an error", () {
      expect(
        () => filters.batch(() {
          filters.toggleBike("b1");
          throw StateError("boom");
        }),
        throwsStateError,
      );
      expect(changes, 1);

      filters.setup = const SetupFilter(tags: {"race"});
      expect(changes, 2);
    });
  });

  group("stravaQuery", () {
    test("no selected bike queries every gear", () {
      expect(filters.stravaQuery(null), const StravaActivityQuery());
    });

    test("a bike with a linked gear queries that gear", () {
      final bike = Bike(name: "Enduro", person: null, stravaGear: "g1");
      expect(filters.stravaQuery(bike), const StravaActivityQuery(gearId: "g1"));
    });

    test("a bike without a linked gear has no query", () {
      final bike = Bike(name: "Hardtail", person: null, stravaGear: null);
      expect(filters.stravaQuery(bike), null);
    });

    group("with activity criteria", () {
      const activity = ActivityFilter(distance: NumericRange(min: 10000), elevationGain: NumericRange(max: 500));

      setUp(() => filters.activity = activity);

      test("no selected bike queries every gear within the ranges", () {
        expect(filters.stravaQuery(null), const StravaActivityQuery(activity: activity));
      });

      test("a bike with a linked gear queries that gear within the ranges", () {
        final bike = Bike(name: "Enduro", person: null, stravaGear: "g1");
        expect(filters.stravaQuery(bike), const StravaActivityQuery(gearId: "g1", activity: activity));
      });

      test("a bike without a linked gear still has no query", () {
        final bike = Bike(name: "Hardtail", person: null, stravaGear: null);
        expect(filters.stravaQuery(bike), null);
      });
    });

    group("with a date range", () {
      const activity = ActivityFilter(distance: NumericRange(min: 10000));
      final may = LocalDateRange(start: DateTime(2024, 5), end: DateTime(2024, 5, 31));

      setUp(() {
        filters.activity = activity;
        filters.dateRange = may;
      });

      test("no selected bike queries every gear within the range and the activity criteria", () {
        expect(filters.stravaQuery(null), StravaActivityQuery(activity: activity, dateRange: may));
      });

      test("a bike with a linked gear queries that gear within the range", () {
        final bike = Bike(name: "Enduro", person: null, stravaGear: "g1");
        expect(filters.stravaQuery(bike), StravaActivityQuery(gearId: "g1", activity: activity, dateRange: may));
      });

      test("a bike without a linked gear still has no query", () {
        final bike = Bike(name: "Hardtail", person: null, stravaGear: null);
        expect(filters.stravaQuery(bike), null);
      });

      test("clearing the range queries every day again", () {
        filters.dateRange = null;
        expect(filters.stravaQuery(null), const StravaActivityQuery(activity: activity));
      });
    });
  });

  group("toJson / restore", () {
    late FilterController restored;
    late int restoredChanges;

    setUp(() {
      restoredChanges = 0;
      restored = FilterController(onChanged: () => restoredChanges++);
    });

    test("round-trips every criterion except the date range", () {
      filters.toggleBike("b1");
      filters.setup = const SetupFilter(tags: {"race"}, bookmarkedOnly: true);
      filters.taskRule = TaskRuleFilter(priorities: const {TaskPriority.high}, tags: const {"fork"});
      filters.layers = const LayerFilter(hidden: {TimelineLayer.activities, TimelineLayer.tasks});
      filters.activity = const ActivityFilter(
        distance: NumericRange(min: 10000, max: 50000),
        elevationGain: NumericRange(max: 500),
      );
      filters.weather = const WeatherFilter(
        hiddenConditions: {Condition.wet, Condition.muddy},
        hiddenTypes: {WeatherType.rain},
        temperature: NumericRange(min: -5, max: 10),
        precipitation: NumericRange(max: 3),
      );
      filters.dateRange = LocalDateRange(start: DateTime(2024, 5), end: DateTime(2024, 5, 31));

      // Through a JSON string, as it is stored.
      restored.restore(jsonDecode(jsonEncode(filters.toJson())) as Map<String, Object?>);

      expect(restored.bikeId, "b1");
      expect(restored.setup, filters.setup);
      expect(restored.taskRule, filters.taskRule);
      expect(restored.layers, filters.layers);
      expect(restored.activity, filters.activity);
      expect(restored.weather, filters.weather);
      expect(restored.dateRange, null);
    });

    test("round-trips the defaults", () {
      restored.restore(jsonDecode(jsonEncode(filters.toJson())) as Map<String, Object?>);

      expect(restored.bikeId, null);
      expect(restored.setup, const SetupFilter());
      expect(restored.taskRule, TaskRuleFilter());
      expect(restored.layers, const LayerFilter());
      expect(restored.activity, const ActivityFilter());
      expect(restored.weather, const WeatherFilter());
    });

    test("fires the callback exactly once", () {
      filters.toggleBike("b1");
      filters.layers = const LayerFilter(hidden: {TimelineLayer.activities});

      restored.restore(filters.toJson());
      expect(restoredChanges, 1);
    });

    test("skips unknown layer and priority names", () {
      restored.restore({
        'layers': {'hidden': ['activities', 'removedLayer']},
        'taskRule': {'priorities': ['high', 'removedPriority']},
      });

      expect(restored.layers, const LayerFilter(hidden: {TimelineLayer.activities}));
      expect(restored.taskRule.priorities, {TaskPriority.high});
    });

    test("missing sections fall back to their defaults", () {
      restored.restore({'bikeId': "b1"});

      expect(restored.bikeId, "b1");
      expect(restored.taskRule, TaskRuleFilter());
      expect(restored.layers, const LayerFilter());
    });

    test("malformed json keeps the criteria and does not fire", () {
      restored.toggleBike("b1");
      restoredChanges = 0;

      restored.restore({'bikeId': 42, 'layers': "activities"});

      expect(restored.bikeId, "b1");
      expect(restored.layers, const LayerFilter());
      expect(restoredChanges, 0);
    });

    test("an inverted saved range is restored open and keeps the other criteria", () {
      restored.restore({
        'activity': {
          'distance': {'min': 50000, 'max': 10000},
          'elevationGain': {'max': 500},
        },
        'weather': {
          'hiddenConditions': ['wet'],
          'temperature': {'min': 20, 'max': 5},
        },
      });

      expect(restored.activity, const ActivityFilter(elevationGain: NumericRange(max: 500)));
      expect(restored.weather, const WeatherFilter(hiddenConditions: {Condition.wet}));
    });

    test("malformed weather json keeps every criterion and does not fire", () {
      const weather = WeatherFilter(hiddenConditions: {Condition.dry});
      restored.toggleBike("b1");
      restored.weather = weather;
      restoredChanges = 0;

      restored.restore({
        'bikeId': "b2",
        'weather': {'temperature': "cold"},
      });

      expect(restored.bikeId, "b1");
      expect(restored.weather, weather);
      expect(restoredChanges, 0);
    });

    test("a restored bike or tag that no longer exists is dropped by normalize", () {
      restored.restore({
        'bikeId': "deleted",
        'setup': {'tags': ['race', 'gone']},
      });
      restored.normalize(bikeIds: ["b1"], setupTags: {"race"}, testSessionNames: {}, taskRuleTags: {});

      expect(restored.bikeId, null);
      expect(restored.setup.tags, {"race"});
    });
  });

  group("normalize", () {
    setUp(() {
      filters.toggleBike("b1");
      filters.setup = const SetupFilter(tags: {"race", "wet"}, bookmarkedOnly: true);
      filters.taskRule = TaskRuleFilter(priorities: const {TaskPriority.high}, tags: const {"service", "fork"});
      filters.layers = const LayerFilter(hidden: {TimelineLayer.tasks});
      filters.activity = const ActivityFilter(distance: NumericRange(min: 10000));
      filters.dateRange = LocalDateRange(start: DateTime(2024, 5), end: DateTime(2024, 5, 31));
      changes = 0;
    });

    test("keeps criteria that still exist", () {
      filters.normalize(
        bikeIds: ["b1", "b2"],
        setupTags: {"race", "wet"},
        testSessionNames: {},
        taskRuleTags: {"service", "fork"},
      );

      expect(filters.bikeId, "b1");
      expect(filters.setup, const SetupFilter(tags: {"race", "wet"}, bookmarkedOnly: true));
      expect(filters.taskRule, TaskRuleFilter(priorities: const {TaskPriority.high}, tags: const {"service", "fork"}));
    });

    test("drops a deleted bike", () {
      filters.normalize(
        bikeIds: ["b2"],
        setupTags: {"race", "wet"},
        testSessionNames: {},
        taskRuleTags: {"service", "fork"},
      );
      expect(filters.bikeId, null);
    });

    test("drops vanished tags and keeps the other criteria", () {
      filters.normalize(bikeIds: ["b1"], setupTags: {"race"}, testSessionNames: {}, taskRuleTags: {"fork"});

      expect(filters.setup, const SetupFilter(tags: {"race"}, bookmarkedOnly: true));
      expect(filters.taskRule, TaskRuleFilter(priorities: const {TaskPriority.high}, tags: const {"fork"}));
    });

    test("never fires the callback", () {
      filters.normalize(bikeIds: [], setupTags: {}, testSessionNames: {}, taskRuleTags: {});

      expect(filters.bikeId, null);
      expect(filters.setup.tags, isEmpty);
      expect(filters.taskRule.tags, isEmpty);
      expect(filters.layers, const LayerFilter(hidden: {TimelineLayer.tasks}));
      expect(filters.activity, const ActivityFilter(distance: NumericRange(min: 10000)));
      expect(filters.dateRange, LocalDateRange(start: DateTime(2024, 5), end: DateTime(2024, 5, 31)));
      expect(changes, 0);
    });
  });
}
