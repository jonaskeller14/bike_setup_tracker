import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/feedback/ride_feedback.dart';
import 'package:bike_setup_tracker/models/feedback/test_session.dart';
import 'package:bike_setup_tracker/models/filters/local_date_range.dart';
import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:bike_setup_tracker/models/filters/setup_filter.dart';
import 'package:bike_setup_tracker/models/filters/task_rule_filter.dart';
import 'package:bike_setup_tracker/models/filters/weather_filter.dart';
import 'package:bike_setup_tracker/models/person.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/models/task/task_association.dart';
import 'package:bike_setup_tracker/models/task/task_entry.dart';
import 'package:bike_setup_tracker/models/task/task_rule.dart';
import 'package:bike_setup_tracker/repositories/filtered_view.dart';
import 'package:bike_setup_tracker/services/component_hierarchy_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, T> byId<T>(Iterable<T> items, String Function(T) id) => {for (final item in items) id(item): item};

void main() {
  final bikes = byId([
    Bike(id: "b1", name: "Bike 1", person: "p1"),
    Bike(id: "b2", name: "Bike 2", person: "p2"),
  ], (bike) => bike.id);

  final persons = byId([Person(id: "p1", name: "Rider 1"), Person(id: "p2", name: "Rider 2")], (person) => person.id);

  Component component(String id, ComponentType type, List<Installation> installations) =>
      Component(id: id, name: id, componentType: type, installations: installations, adjustments: const []);

  // fork and its damper sit on b1, shock on b2, the wheel was archived, and the
  // seal's parent component is in the trash.
  final components = byId([
    component("fork", ComponentType.fork, [Installation.sinceBeginning(parent: "b1")]),
    component("damper", ComponentType.other, [Installation.componentSinceBeginning(parentComponentId: "fork")]),
    component("shock", ComponentType.shock, [Installation.sinceBeginning(parent: "b2")]),
    component("wheel", ComponentType.other, [
      Installation.sinceBeginning(parent: "b1"),
      Archival(dateTimeUTC: DateTime.utc(2024), dateTimeLocal: DateTime(2024)),
    ]),
    component("seal", ComponentType.other, [Installation.componentSinceBeginning(parentComponentId: "trashed")]),
  ], (component) => component.id);

  FilteredView build({
    String? bikeId,
    Map<String, Component>? rawComponents,
    Map<String, Setup> setups = const {},
    Map<String, TaskRule> taskRules = const {},
    Map<String, TaskEntry> taskEntries = const {},
    Map<String, RideFeedback> feedbacks = const {},
    Map<String, TestSession> testSessions = const {},
    SetupFilter setupFilter = const SetupFilter(),
    TaskRuleFilter? taskRuleFilter,
    LocalDateRange? dateRange,
    WeatherFilter weatherFilter = const WeatherFilter(),
  }) {
    final allComponents = rawComponents ?? components;
    return FilteredView(
      bikes: bikes,
      components: allComponents,
      setups: setups,
      persons: persons,
      taskRules: taskRules,
      taskEntries: taskEntries,
      feedbacks: feedbacks,
      testSessions: testSessions,
      ratedSetupIdOf: (feedback) => feedback.setupId,
      hierarchy: ComponentHierarchyResolver(allComponents, deletedComponentIds: const {"trashed"}),
      bikeId: bikeId,
      dateRange: dateRange,
      setupFilter: setupFilter,
      taskRuleFilter: taskRuleFilter ?? TaskRuleFilter(),
      weatherFilter: weatherFilter,
    );
  }

  group("bikes and persons", () {
    test("without a bike the raw maps pass through", () {
      final view = build();
      expect(view.bikes, same(bikes));
      expect(view.persons, same(persons));
    });

    test("a selected bike keeps only that bike and its rider", () {
      final view = build(bikeId: "b2");
      expect(view.bikes.keys, ["b2"]);
      expect(view.persons.keys, ["p2"]);
    });
  });

  group("components", () {
    test("archived and deleted components are excluded even without a bike", () {
      expect(build().components.keys, ["fork", "damper", "shock"]);
    });

    test("a selected bike keeps its components, including nested ones", () {
      expect(build(bikeId: "b1").components.keys, ["fork", "damper"]);
      expect(build(bikeId: "b2").components.keys, ["shock"]);
    });
  });

  group("setups", () {
    Setup setup(String id, String bike, {Set<String> tags = const {}, bool isBookmarked = false}) => Setup(
      id: id,
      tags: tags,
      isBookmarked: isBookmarked,
      datetime: DateTime.utc(2024),
      datetimeLocal: DateTime(2024),
      bike: bike,
      person: null,
      bikeAdjustmentValues: const {},
      personAdjustmentValues: const {},
    );
    final setups = byId([
      setup("s1", "b1", tags: {"race"}, isBookmarked: true),
      setup("s2", "b1", tags: {"race"}),
      setup("s3", "b1"),
      setup("s4", "b2", tags: {"race"}, isBookmarked: true),
    ], (setup) => setup.id);

    test("without criteria every setup is kept", () {
      expect(build(setups: setups).setups.keys, ["s1", "s2", "s3", "s4"]);
    });

    test("bike scope", () {
      expect(build(setups: setups, bikeId: "b1").setups.keys, ["s1", "s2", "s3"]);
    });

    test("bike scope combines with tags and bookmarks", () {
      final view = build(
        setups: setups,
        bikeId: "b1",
        setupFilter: const SetupFilter(tags: {"race"}, bookmarkedOnly: true),
      );
      expect(view.setups.keys, ["s1"]);
    });
  });

  group("feedbacks and test sessions", () {
    RideFeedback feedback(String id, String bike, DateTime local) =>
        RideFeedback(id: id, bike: bike, setupId: "s", dateTimeUTC: local.toUtc(), dateTimeLocal: local);
    TestSession session(String id, String bike, DateTime local) => TestSession(
      id: id,
      bike: bike,
      adjustmentIds: const [],
      startedAtUTC: local.toUtc(),
      startedAtLocal: local,
    );

    final feedbacks = {
      "f1": feedback("f1", "b1", DateTime(2024, 5, 10)),
      "f2": feedback("f2", "b1", DateTime(2024, 5, 20)),
      "f3": feedback("f3", "b2", DateTime(2024, 5, 10)),
    };
    final testSessions = {
      "t1": session("t1", "b1", DateTime(2024, 5, 10)),
      "t2": session("t2", "b2", DateTime(2024, 5, 20)),
    };

    test("without criteria everything is kept", () {
      final view = build(feedbacks: feedbacks, testSessions: testSessions);

      expect(view.feedbacks.keys, ["f1", "f2", "f3"]);
      expect(view.testSessions.keys, ["t1", "t2"]);
    });

    test("bike scope", () {
      final view = build(feedbacks: feedbacks, testSessions: testSessions, bikeId: "b1");

      expect(view.feedbacks.keys, ["f1", "f2"]);
      expect(view.testSessions.keys, ["t1"]);
    });

    test("the date range narrows feedbacks by local day but leaves sessions alone", () {
      final view = build(
        feedbacks: feedbacks,
        testSessions: testSessions,
        dateRange: LocalDateRange(start: DateTime(2024, 5, 10), end: DateTime(2024, 5, 12)),
        bikeId: "b1",
      );

      expect(view.feedbacks.keys, ["f1"]);
      expect(view.testSessions.keys, ["t1"]);
      expect(
        build(
          testSessions: testSessions,
          dateRange: LocalDateRange(start: DateTime(2020), end: DateTime(2020, 12, 31)),
        ).testSessions.keys,
        ["t1", "t2"],
      );
    });

    test("with a setup filter, a feedback follows the setup it rates", () {
      Setup run(String id, {String? testSessionId}) => Setup(
        id: id,
        tags: const {},
        datetime: DateTime.utc(2024, 5, 10),
        datetimeLocal: DateTime(2024, 5, 10),
        bike: "b1",
        person: null,
        bikeAdjustmentValues: const {},
        personAdjustmentValues: const {},
        testSessionId: testSessionId,
      );
      final setups = byId([run("r1", testSessionId: "t1"), run("plain")], (setup) => setup.id);
      RideFeedback rating(String id, String setupId) => RideFeedback(
        id: id,
        bike: "b1",
        setupId: setupId,
        dateTimeUTC: DateTime.utc(2024, 5, 11),
        dateTimeLocal: DateTime(2024, 5, 11),
      );
      final ratings = byId([rating("onRun", "r1"), rating("onPlain", "plain"), rating("onGone", "gone")], (f) => f.id);

      final filtered = build(
        setups: setups,
        feedbacks: ratings,
        testSessions: testSessions,
        setupFilter: const SetupFilter(testSessionNames: {SetupFilter.unnamedTestSession}),
      );
      expect(filtered.setups.keys, ["r1"]);
      expect(filtered.feedbacks.keys, ["onRun"]);

      final unfiltered = build(setups: setups, feedbacks: ratings, testSessions: testSessions);
      expect(unfiltered.feedbacks.keys, ["onRun", "onPlain", "onGone"], reason: 'no setup filter, nothing follows');
    });

    group("emptyTestSessions", () {
      // t1 lost its runs, t2 still has one.
      final run = Setup(
        id: "r",
        tags: const {"race"},
        datetime: DateTime.utc(2024, 5, 20),
        datetimeLocal: DateTime(2024, 5, 20),
        bike: "b2",
        person: null,
        bikeAdjustmentValues: const {},
        personAdjustmentValues: const {},
        testSessionId: "t2",
      );

      FilteredView view({String? bikeId, LocalDateRange? dateRange, SetupFilter setupFilter = const SetupFilter()}) =>
          build(setups: {"r": run}, testSessions: testSessions, bikeId: bikeId, dateRange: dateRange, setupFilter: setupFilter);

      test("holds only sessions without any run", () {
        expect(view().emptyTestSessions.keys, ["t1"]);
      });

      test("a session whose runs are filtered out is not empty", () {
        final hidden = view(dateRange: LocalDateRange(start: DateTime(2024, 5, 10), end: DateTime(2024, 5, 12)));
        expect(hidden.setups, isEmpty);
        expect(hidden.emptyTestSessions.keys, ["t1"]);
      });

      test("the bike scope applies", () {
        expect(view(bikeId: "b1").emptyTestSessions.keys, ["t1"]);
        expect(view(bikeId: "b2").emptyTestSessions, isEmpty);
      });

      test("the date range applies to its start", () {
        final outside = LocalDateRange(start: DateTime(2024, 5, 11), end: DateTime(2024, 5, 31));
        expect(view(dateRange: outside).emptyTestSessions, isEmpty);
      });

      test("tags and bookmarks exclude it, the session filter goes by name", () {
        expect(view(setupFilter: const SetupFilter(tags: {"race"})).emptyTestSessions, isEmpty);
        expect(view(setupFilter: const SetupFilter(bookmarkedOnly: true)).emptyTestSessions, isEmpty);
        expect(view(setupFilter: const SetupFilter(testSessionNames: {"Other"})).emptyTestSessions, isEmpty);
        expect(
          view(setupFilter: const SetupFilter(testSessionNames: {SetupFilter.unnamedTestSession})).emptyTestSessions.keys,
          ["t1"],
        );
      });
    });
  });

  group("weather", () {
    ContextWeather weather({double? temperature, Condition? condition}) =>
        ContextWeather(currentDateTime: DateTime.utc(2024, 5, 10), currentTemperature: temperature, condition: condition);
    final wet = weather(temperature: 4, condition: Condition.wet);
    final dry = weather(temperature: 22, condition: Condition.dry);

    Setup setup(String id, ContextWeather? weather, {String bike = "b1", DateTime? local}) => Setup(
      id: id,
      tags: const {},
      datetime: (local ?? DateTime(2024, 5, 10)).toUtc(),
      datetimeLocal: local ?? DateTime(2024, 5, 10),
      bike: bike,
      person: null,
      bikeAdjustmentValues: const {},
      personAdjustmentValues: const {},
      weather: weather,
    );
    RideFeedback feedback(String id, String setupId, ContextWeather? weather) => RideFeedback(
      id: id,
      bike: "b1",
      setupId: setupId,
      dateTimeUTC: DateTime.utc(2024, 5, 10),
      dateTimeLocal: DateTime(2024, 5, 10),
      weather: weather,
    );

    final setups = byId([
      setup("wetSetup", wet),
      setup("drySetup", dry),
      setup("noWeather", null),
      setup("otherBike", wet, bike: "b2"),
      setup("lateWet", wet, local: DateTime(2024, 6, 1)),
    ], (setup) => setup.id);
    // Each feedback is named after its own weather, then the weather of the setup it rates.
    final feedbacks = byId([
      feedback("wetOnDry", "drySetup", wet),
      feedback("dryOnWet", "wetSetup", dry),
      feedback("noneOnWet", "wetSetup", null),
    ], (feedback) => feedback.id);

    const wetFilter = WeatherFilter(hiddenConditions: {Condition.dry, Condition.moist, Condition.muddy});

    test("without a criterion nothing changes", () {
      final view = build(setups: setups, feedbacks: feedbacks);
      expect(view.setups.keys, setups.keys);
      expect(view.feedbacks.keys, feedbacks.keys);
    });

    test("narrows setups on their weather and hides those without", () {
      expect(build(setups: setups, weatherFilter: wetFilter).setups.keys, ["wetSetup", "otherBike", "lateWet"]);
      expect(
        build(setups: setups, weatherFilter: const WeatherFilter(temperature: NumericRange(min: 10))).setups.keys,
        ["drySetup"],
      );
    });

    test("a feedback matches on its own weather, not on its setup's", () {
      final view = build(setups: setups, feedbacks: feedbacks, weatherFilter: wetFilter);
      expect(view.feedbacks.keys, ["wetOnDry"]);
    });

    test("with a setup filter too, a feedback must rate a matching setup and match on its own weather", () {
      final tagged = {
        ...setups,
        "taggedWet": setup("taggedWet", wet).copyWith(tags: {"race"}),
      };
      final ratings = {
        ...feedbacks,
        "wetOnTagged": feedback("wetOnTagged", "taggedWet", wet),
        "dryOnTagged": feedback("dryOnTagged", "taggedWet", dry),
      };
      final view = build(
        setups: tagged,
        feedbacks: ratings,
        setupFilter: const SetupFilter(tags: {"race"}),
        weatherFilter: wetFilter,
      );
      expect(view.setups.keys, ["taggedWet"]);
      expect(view.feedbacks.keys, ["wetOnTagged"]);
    });

    test("combines with the bike scope and the date range", () {
      final view = build(
        setups: setups,
        bikeId: "b1",
        dateRange: LocalDateRange(start: DateTime(2024, 5, 1), end: DateTime(2024, 5, 31)),
        weatherFilter: wetFilter,
      );
      expect(view.setups.keys, ["wetSetup"]);
    });

    test("hides empty test sessions only while a criterion is on", () {
      final sessions = {
        "empty": TestSession(
          id: "empty",
          bike: "b1",
          adjustmentIds: const [],
          startedAtUTC: DateTime.utc(2024, 5, 10),
          startedAtLocal: DateTime(2024, 5, 10),
        ),
      };
      expect(build(testSessions: sessions).emptyTestSessions.keys, ["empty"]);
      expect(build(testSessions: sessions, weatherFilter: wetFilter).emptyTestSessions, isEmpty);
      expect(build(testSessions: sessions, weatherFilter: wetFilter).testSessions.keys, ["empty"]);
    });
  });

  group("task rules", () {
    TaskRule rule(
      String id, {
      TaskAssociation association = const GeneralTaskAssociation(),
      TaskPriority priority = TaskPriority.medium,
      Set<String> tags = const {},
    }) => TaskRule(id: id, name: id, association: association, priority: priority, tags: tags);
    final taskRules = byId([
      rule("general", priority: TaskPriority.high, tags: {"service"}),
      rule("bike1", association: const BikeTaskAssociation("b1"), tags: {"service"}),
      rule("bike2", association: const BikeTaskAssociation("b2")),
      rule("fork", association: const ComponentTaskAssociation("fork"), priority: TaskPriority.high),
      rule("shock", association: const ComponentTaskAssociation("shock")),
      rule("wheel", association: const ComponentTaskAssociation("wheel")),
      rule("seal", association: const ComponentTaskAssociation("seal")),
      rule("unknown", association: const ComponentTaskAssociation("missing")),
    ], (rule) => rule.id);

    TaskEntry entry(String id, String taskRule) =>
        TaskEntry(id: id, name: id, dateTimeUTC: DateTime.utc(2024), dateTimeLocal: DateTime(2024), taskRule: taskRule);
    final taskEntries = byId([
      entry("generalDone", "general"),
      entry("forkDone", "fork"),
      entry("shockDone", "shock"),
    ], (entry) => entry.id);

    test("rules of archived, deleted and unknown components are out of scope", () {
      final view = build(taskRules: taskRules);
      expect(view.taskRulesInScope.keys, ["general", "bike1", "bike2", "fork", "shock"]);
      expect(view.taskRules.keys, view.taskRulesInScope.keys);
    });

    test("a selected bike keeps general rules and the bike's own", () {
      expect(build(taskRules: taskRules, bikeId: "b1").taskRulesInScope.keys, ["general", "bike1", "fork"]);
    });

    test("priority and tags narrow taskRules but not taskRulesInScope", () {
      final byPriority = build(
        taskRules: taskRules,
        bikeId: "b1",
        taskRuleFilter: TaskRuleFilter(priorities: const {TaskPriority.high}),
      );
      expect(byPriority.taskRulesInScope.keys, ["general", "bike1", "fork"]);
      expect(byPriority.taskRules.keys, ["general", "fork"]);

      final byTag = build(
        taskRules: taskRules,
        bikeId: "b1",
        taskRuleFilter: TaskRuleFilter(tags: const {"service"}),
      );
      expect(byTag.taskRules.keys, ["general", "bike1"]);
    });

    test("open rules are the filtered rules without an entry", () {
      expect(build(taskRules: taskRules, taskEntries: taskEntries).openTaskRules.keys, ["bike1", "bike2"]);
      expect(build(taskRules: taskRules, taskEntries: taskEntries, bikeId: "b1").openTaskRules.keys, ["bike1"]);
    });

    test("task entries follow their rules", () {
      expect(build(taskRules: taskRules, taskEntries: taskEntries).taskEntries.keys, [
        "generalDone",
        "forkDone",
        "shockDone",
      ]);
      expect(build(taskRules: taskRules, taskEntries: taskEntries, bikeId: "b1").taskEntries.keys, [
        "generalDone",
        "forkDone",
      ]);

      final byTag = build(
        taskRules: taskRules,
        taskEntries: taskEntries,
        taskRuleFilter: TaskRuleFilter(tags: const {"service"}),
      );
      expect(byTag.taskEntries.keys, ["generalDone"]);
    });
  });

  group("installations", () {
    // The mover went from b1 to b2 and was then taken off; the spare was added
    // to b1 later on.
    final moving = byId([
      component("mover", ComponentType.other, [
        Installation.sinceBeginning(parent: "b1"),
        Installation(parent: "b2", id: "toB2", dateTimeUTC: DateTime.utc(2024), dateTimeLocal: DateTime(2024)),
        Uninstallation(id: "off", dateTimeUTC: DateTime.utc(2024, 6), dateTimeLocal: DateTime(2024, 6)),
      ]),
      component("spare", ComponentType.other, [
        Installation(parent: "b1", id: "added", dateTimeUTC: DateTime.utc(2024, 3), dateTimeLocal: DateTime(2024, 3)),
      ]),
    ], (component) => component.id);

    List<String> ids(FilteredView view) => view.installations.map((resolved) => resolved.installation.id).toList();

    test("since-beginning installations are skipped and origins resolved", () {
      final view = build(rawComponents: moving);
      expect(ids(view), ["toB2", "off", "added"]);

      final [toB2, off, added] = view.installations;
      expect((toB2.originParent, toB2.isInitial), ("b1", false));
      expect((off.originParent, off.isInitial), ("b2", false));
      expect((added.originParent, added.isInitial), (null, true));
    });

    test("a selected bike matches as origin or as target", () {
      expect(ids(build(rawComponents: moving, bikeId: "b1")), ["toB2", "added"]);
      expect(ids(build(rawComponents: moving, bikeId: "b2")), ["toB2", "off"]);
    });
  });

  group("date range", () {
    // May 10th to 12th. Every entry kind has one entry just outside and one
    // just inside each end, named after where it falls.
    final range = LocalDateRange(start: DateTime(2024, 5, 10), end: DateTime(2024, 5, 12));
    final moments = {
      "before": DateTime(2024, 5, 9, 23, 59),
      "first": DateTime(2024, 5, 10),
      "last": DateTime(2024, 5, 12, 23, 59),
      "after": DateTime(2024, 5, 13),
    };

    Setup setup(String id, DateTime local, {String bike = "b1", DateTime? utc}) => Setup(
      id: id,
      tags: const {},
      datetime: utc ?? local.toUtc(),
      datetimeLocal: local,
      bike: bike,
      person: null,
      bikeAdjustmentValues: const {},
      personAdjustmentValues: const {},
    );

    final setups = {for (final MapEntry(:key, :value) in moments.entries) key: setup(key, value)};
    final taskRules = byId([
      TaskRule(id: "done", name: "done", tags: const {}),
      TaskRule(id: "open", name: "open", tags: const {}),
    ], (rule) => rule.id);
    final taskEntries = {
      for (final MapEntry(:key, :value) in moments.entries)
        key: TaskEntry(id: key, name: key, dateTimeUTC: value.toUtc(), dateTimeLocal: value, taskRule: "done"),
    };
    // The mover swaps between the two bikes at every moment.
    final moving = byId([
      component("mover", ComponentType.other, [
        Installation.sinceBeginning(parent: "b1"),
        for (final (index, MapEntry(:key, :value)) in moments.entries.indexed)
          Installation(parent: index.isEven ? "b2" : "b1", id: key, dateTimeUTC: value.toUtc(), dateTimeLocal: value),
      ]),
    ], (component) => component.id);

    FilteredView view({LocalDateRange? dateRange, String? bikeId}) => build(
      rawComponents: moving,
      setups: setups,
      taskRules: taskRules,
      taskEntries: taskEntries,
      dateRange: dateRange,
      bikeId: bikeId,
    );

    List<String> installationIds(FilteredView view) =>
        view.installations.map((resolved) => resolved.installation.id).toList();

    test("without a range every entry is kept", () {
      final unfiltered = view();

      expect(unfiltered.setups.keys, moments.keys);
      expect(unfiltered.taskEntries.keys, moments.keys);
      expect(installationIds(unfiltered), moments.keys);
    });

    test("narrows every timeline entry kind to the days of the range, both ends inclusive", () {
      final filtered = view(dateRange: range);

      expect(filtered.setups.keys, ["first", "last"]);
      expect(filtered.taskEntries.keys, ["first", "last"]);
      expect(installationIds(filtered), ["first", "last"]);
    });

    test("an installation in range keeps the origin it had before the range", () {
      final first = view(dateRange: range).installations.first;

      expect((first.installation.parent, first.originParent, first.isInitial), ("b1", "b2", false));
    });

    test("compares the local day, not the UTC instant", () {
      // Recorded late on the 12th in a time zone behind UTC, and early on the
      // 10th in one ahead of it.
      final floating = byId([
        setup("lateEvening", DateTime(2024, 5, 12, 22), utc: DateTime.utc(2024, 5, 13, 5)),
        setup("earlyMorning", DateTime(2024, 5, 10, 2), utc: DateTime.utc(2024, 5, 9, 16)),
        setup("utcInRangeOnly", DateTime(2024, 5, 13, 1), utc: DateTime.utc(2024, 5, 12, 23)),
      ], (setup) => setup.id);

      expect(build(setups: floating, dateRange: range).setups.keys, ["lateEvening", "earlyMorning"]);
    });

    test("combines with the bike scope", () {
      final mixed = {...setups, "otherBike": setup("otherBike", DateTime(2024, 5, 11), bike: "b2")};

      expect(build(setups: mixed, dateRange: range).setups.keys, ["first", "last", "otherBike"]);
      expect(build(setups: mixed, dateRange: range, bikeId: "b1").setups.keys, ["first", "last"]);
      expect(installationIds(view(dateRange: range, bikeId: "b1")), ["first", "last"]);
    });

    test("does not narrow task rules, and a rule whose entries are hidden stays done", () {
      final outside = view(dateRange: LocalDateRange(start: DateTime(2020), end: DateTime(2020, 12, 31)));

      expect(outside.taskEntries, isEmpty);
      expect(outside.taskRulesInScope.keys, ["done", "open"]);
      expect(outside.taskRules.keys, ["done", "open"]);
      expect(outside.openTaskRules.keys, ["open"]);
    });
  });

  test("a result is computed once per snapshot", () {
    final view = build(bikeId: "b1");
    expect(view.components, same(view.components));
    expect(view.installations, same(view.installations));
  });
}
