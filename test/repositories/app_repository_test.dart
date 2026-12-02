import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/database/mappers.dart';
import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/context/context_position.dart';
import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/context/weather_bounds.dart';
import 'package:bike_setup_tracker/models/feedback/feedback_comparison.dart';
import 'package:bike_setup_tracker/models/feedback/feedback_key.dart';
import 'package:bike_setup_tracker/models/feedback/feedback_observation.dart';
import 'package:bike_setup_tracker/models/feedback/feedback_vocabulary.dart';
import 'package:bike_setup_tracker/models/feedback/ride_feedback.dart';
import 'package:bike_setup_tracker/models/feedback/test_session.dart';
import 'package:bike_setup_tracker/models/feedback/test_session_lock_event.dart';
import 'package:bike_setup_tracker/models/feedback/test_session_method.dart';
import 'package:bike_setup_tracker/models/filters/setup_filter.dart';
import 'package:bike_setup_tracker/models/filters/task_rule_filter.dart';
import 'package:bike_setup_tracker/models/person.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/models/strava/strava_activity.dart';
import 'package:bike_setup_tracker/models/task/task_association.dart';
import 'package:bike_setup_tracker/models/task/task_entry.dart';
import 'package:bike_setup_tracker/models/task/task_rule.dart';
import 'package:bike_setup_tracker/models/task/task_threshold/task_threshold.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/test_session/session_progress.dart';
import 'package:bike_setup_tracker/utils/unit_conversion.dart';
import 'package:drift/drift.dart' show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Allow Drift streams to propagate through subscriptions.
Future<void> pumpEventQueue() => Future.delayed(const Duration(milliseconds: 100));

void main() {
  group("AppRepository - Bikes", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      // Wait for repository to initialize/fetch initial empty state
      await pumpEventQueue();
    });

    tearDown(() async {
      await database.close();
    });

    test("addBike", () async {
      await repository.addBikes([bike1]);
      await pumpEventQueue();
      
      expect(repository.bikes.containsKey(bike1.id), true);
    });

    test("removeBike (unselected)", () async {
      await repository.addBikes([bike1]);
      await pumpEventQueue();
      await repository.removeBikes([bike1]);
      await pumpEventQueue();

      expect(repository.bikes.containsKey(bike1.id), false);
    });

    test("restoreBike", () async {
      await repository.addBikes([bike1]);
      await pumpEventQueue();
      await repository.removeBikes([bike1]);
      await pumpEventQueue();
      await repository.restoreBikes([bike1]);
      await pumpEventQueue();

      expect(repository.bikes.containsKey(bike1.id), true);
    });

    test("removeBike (selected)", () async {
      await repository.addBikes([bike1]);
      await pumpEventQueue();
      repository.filters.toggleBike(bike1.id);
      await pumpEventQueue();

      expect(repository.filters.bikeId == bike1.id, true);

      await repository.removeBikes([bike1]);
      await pumpEventQueue();

      expect(repository.filters.bikeId == null, true);
      expect(repository.bikes.containsKey(bike1.id), false);
    });
  });

  group("AppRepository - Components", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    late Component component1;

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
      component1 = Component(
        name: "Component #1", 
        installations: [Installation.sinceBeginning(parent: bike1.id)], 
        componentType: ComponentType.fork, 
        adjustments: const []
      );
    });

    tearDown(() async {
      await database.close();
    });

    test("addComponent", () async {
      await repository.addBikes([bike1]);
      await repository.addComponents([component1]);
      await pumpEventQueue();
      
      expect(repository.components.containsKey(component1.id), true);
    });

    test("removeComponents", () async {
      await repository.addBikes([bike1]);
      await repository.addComponents([component1]);
      await pumpEventQueue();
      await repository.removeComponents([component1]);
      await pumpEventQueue();

      expect(repository.components.containsKey(component1.id), false);
    });

    test("editComponents applies every edit of a swap", () async {
      final spare = Component(
        name: "Spare Fork",
        installations: const [],
        componentType: ComponentType.fork,
        adjustments: const [],
      );
      await repository.addBikes([bike1]);
      await repository.addComponents([component1, spare]);
      await pumpEventQueue();

      final at = DateTime.utc(2024, 6, 1);
      await repository.editComponents([
        spare.copyWith(installations: [
          Installation(parent: bike1.id, dateTimeUTC: at, dateTimeLocal: at.toLocal()),
        ]),
        component1.copyWith(installations: [
          ...component1.installations,
          Installation(parent: null, dateTimeUTC: at, dateTimeLocal: at.toLocal()),
        ]),
      ]);
      await pumpEventQueue();

      expect(repository.components[spare.id]?.parentId, bike1.id);
      expect(repository.components[component1.id]?.parentId, null);
      expect(repository.components[component1.id]?.installations.length, 2);
    });
  });

  group("AppRepository - Setups", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    late Setup setup1;

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
      setup1 = Setup(
        name: "Setup #1", 
        tags: const {},
        datetime: DateTime(2000).toUtc(),
        datetimeLocal: DateTime(2000).toLocal(),
        bike: bike1.id, 
        person: null, 
        bikeAdjustmentValues: const {}, 
        personAdjustmentValues: const {},
      );
    });

    tearDown(() async {
      await database.close();
    });

    test("addSetup", () async {
      await repository.addBikes([bike1]);
      await repository.addSetups([setup1]);
      await pumpEventQueue();
      
      expect(repository.setups.containsKey(setup1.id), true);
    });

    test("restoreBike preserves setup adjustment values", () async {
      final adjustment = NumericalAdjustment(
        name: "Pressure",
        notes: "",
        unit: AdjustmentUnit.fromLegacy("psi"),
      );
      final bikeWithAdj = bike1.copyWith(id: bike1.id);
      final component = Component(
        name: "Fork",
        componentType: ComponentType.fork,
        adjustments: [adjustment],
        installations: [Installation.sinceBeginning(parent: bikeWithAdj.id)],
      );
      
      final setupWithVals = setup1.copyWith(
        bike: bikeWithAdj.id,
        bikeAdjustmentValues: {adjustment.id: const NumericalValue(100.0)},
      );

      await repository.addBikes([bikeWithAdj]);
      await repository.addComponents([component]);
      await repository.addSetups([setupWithVals]);
      await pumpEventQueue();

      expect(repository.setups[setupWithVals.id]?.bikeAdjustmentValues[adjustment.id], const NumericalValue(100.0));

      // Simulate BikeActions.removeBike logic
      final obsoleteComponents = repository.components.values.where((c) => c.parentId == bikeWithAdj.id).toList();
      final obsoleteSetups = repository.setups.values.where((s) => s.bike == bikeWithAdj.id).toList();

      await repository.removeBikes([bikeWithAdj]);
      await repository.removeComponents(obsoleteComponents);
      await repository.removeSetups(obsoleteSetups);
      await pumpEventQueue();

      expect(repository.bikes.containsKey(bikeWithAdj.id), false);
      expect(repository.setups.containsKey(setupWithVals.id), false);
      
      final deletedSetup = repository.deletedSetups.firstWhere((s) => s.id == setupWithVals.id);
      expect(deletedSetup.bikeAdjustmentValues.isEmpty, true); // This is the bug: it should NOT be empty but it IS

      // Restore using the object from the repository's deleted list (simulating TrashPage)
      await repository.restoreBikes([bikeWithAdj]);
      await repository.restoreComponents(obsoleteComponents);
      await repository.restoreSetups([deletedSetup]);
      await pumpEventQueue();

      expect(repository.bikes.containsKey(bikeWithAdj.id), true);
      expect(repository.setups.containsKey(setupWithVals.id), true);
      // This is expected to fail before the fix
      expect(repository.setups[setupWithVals.id]?.bikeAdjustmentValues[adjustment.id], const NumericalValue(100.0));
    });

    test("restoreBike preserves component installations", () async {
      final bikeWithComp = bike1.copyWith(id: bike1.id);
      final component = Component(
        name: "Fork",
        componentType: ComponentType.fork,
        adjustments: const [],
        installations: [
          Installation.sinceBeginning(parent: bikeWithComp.id),
          Installation(
            parent: null, // Archive
            dateTimeUTC: DateTime(2025, 1, 1).toUtc(),
            dateTimeLocal: DateTime(2025, 1, 1).toLocal(),
          ),
        ],
      );

      await repository.addBikes([bikeWithComp]);
      await repository.addComponents([component]);
      await pumpEventQueue();

      expect(repository.components[component.id]?.installations.length, 2);

      // Simulate removal
      final obsoleteComponents = [repository.components[component.id]!];
      await repository.removeComponents(obsoleteComponents);
      await pumpEventQueue();

      expect(repository.components.containsKey(component.id), false);
      final deletedComponent = repository.deletedComponents.firstWhere((c) => c.id == component.id);
      
      // The current implementation uses toModel(installations: []) for deleted components
      expect(deletedComponent.installations.isEmpty, true);

      // Restore
      await repository.restoreComponents([deletedComponent]);
      await pumpEventQueue();

      expect(repository.components.containsKey(component.id), true);
      // This should ALREADY pass because restoreComponents uses updateComponent (root only)
      expect(repository.components[component.id]?.installations.length, 2);
    });

    test("bookmark filter narrows view.setups to bookmarked setups", () async {
      final bookmarked = setup1.copyWith(isBookmarked: true);
      final plain = Setup(
        name: "Setup #2",
        tags: const {},
        datetime: DateTime(2001).toUtc(),
        datetimeLocal: DateTime(2001).toLocal(),
        bike: bike1.id,
        person: null,
        bikeAdjustmentValues: const {},
        personAdjustmentValues: const {},
      );

      await repository.addBikes([bike1]);
      await repository.addSetups([bookmarked, plain]);
      await pumpEventQueue();

      expect(repository.view.setups.keys.toSet(), {bookmarked.id, plain.id});

      repository.filters.setup = const SetupFilter(bookmarkedOnly: true);
      expect(repository.view.setups.keys.toSet(), {bookmarked.id});

      repository.filters.setup = const SetupFilter();
      expect(repository.view.setups.keys.toSet(), {bookmarked.id, plain.id});
    });

    group("value types at the write boundary", () {
      final rebound = StepAdjustment(
        name: "Rebound",
        notes: null,
        unit: null,
        step: 1,
        min: 0,
        max: 10,
        visualization: StepAdjustmentVisualization.slider,
      );

      setUp(() async {
        await repository.addBikes([bike1]);
        await repository.addComponents([
          Component(
            name: "Fork",
            componentType: ComponentType.fork,
            adjustments: [rebound],
            installations: [Installation.sinceBeginning(parent: bike1.id)],
          ),
        ]);
        await pumpEventQueue();
      });

      test("a value that does not match its adjustment type asserts on add and edit", () async {
        final mismatched = setup1.copyWith(bikeAdjustmentValues: {rebound.id: const NumericalValue(5.0)});

        await expectLater(repository.addSetups([mismatched]), throwsA(isA<AssertionError>()));
        await expectLater(repository.editSetups([mismatched]), throwsA(isA<AssertionError>()));
        await pumpEventQueue();
        expect(repository.setups.containsKey(setup1.id), isFalse);
      });

      test("matching values and values of unknown adjustments are written", () async {
        final setup = setup1.copyWith(bikeAdjustmentValues: {
          rebound.id: const StepValue(5),
          'removed-adjustment': const UnresolvedValue('"kept"'),
        });

        await repository.addSetups([setup]);
        await pumpEventQueue();

        expect(repository.setups[setup1.id]!.bikeAdjustmentValues[rebound.id], const StepValue(5));
      });
    });
  });

  group("AppRepository - Persons", () {
    late AppDatabase database;
    late AppRepository repository;
    final person1 = Person(name: "Person #1", adjustments: const []);

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
    });

    tearDown(() async {
      await database.close();
    });

    test("addPerson", () async {
      await repository.addPersons([person1]);
      await pumpEventQueue();
      
      expect(repository.persons.containsKey(person1.id), true);
    });

    test("restorePerson preserves adjustments", () async {
      final adjustment = NumericalAdjustment(
        name: "Weight",
        notes: "",
        unit: AdjustmentUnit.fromLegacy("kg"),
      );
      final personWithAdj = person1.copyWith(id: person1.id, adjustments: [adjustment]);

      await repository.addPersons([personWithAdj]);
      await pumpEventQueue();

      expect(repository.persons[personWithAdj.id]?.adjustments.length, 1);

      // Remove
      await repository.removePersons([personWithAdj]);
      await pumpEventQueue();

      expect(repository.persons.containsKey(personWithAdj.id), false);
      final deletedPerson = repository.deletedPersons.firstWhere((p) => p.id == personWithAdj.id);
      expect(deletedPerson.adjustments.isEmpty, true);

      // Restore
      await repository.restorePersons([deletedPerson]);
      await pumpEventQueue();

      expect(repository.persons.containsKey(personWithAdj.id), true);
      expect(repository.persons[personWithAdj.id]?.adjustments.length, 1);
    });
  });

  group("AppRepository - recordedValues", () {
    late AppDatabase database;
    late AppRepository repository;

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
    });

    tearDown(() async {
      await database.close();
    });

    Setup buildSetup(
      String bikeId, {
      String? name = "Setup",
      DateTime? day,
      Map<String, AdjustmentValue>? bikeValues,
      Map<String, AdjustmentValue>? personValues,
    }) => Setup(
      name: name,
      tags: const {},
      datetime: (day ?? DateTime(2020)).toUtc(),
      datetimeLocal: day ?? DateTime(2020),
      bike: bikeId,
      person: null,
      bikeAdjustmentValues: bikeValues ?? {},
      personAdjustmentValues: personValues ?? {},
    );

    Component buildFork(Bike bike, Adjustment adjustment) => Component(
      name: "Fork",
      componentType: ComponentType.fork,
      adjustments: [adjustment],
      installations: [Installation.sinceBeginning(parent: bike.id)],
    );

    test("returns component adjustment values of live and deleted setups, newest first", () async {
      final bike = Bike(name: "B", person: null);
      final adj = NumericalAdjustment(name: "Pressure", notes: null, unit: null);
      final old = buildSetup(bike.id, name: "Old", day: DateTime(2020, 1, 1), bikeValues: {adj.id: const NumericalValue(1)});
      final recent = buildSetup(bike.id, name: "Recent", day: DateTime(2022, 1, 1), bikeValues: {adj.id: const NumericalValue(3)});
      final gone = buildSetup(bike.id, name: "Gone", day: DateTime(2021, 1, 1), bikeValues: {adj.id: const NumericalValue(2)});
      await repository.addBikes([bike]);
      await repository.addComponents([buildFork(bike, adj)]);
      await repository.addSetups([old, recent, gone]);
      await pumpEventQueue();
      await repository.removeSetups([gone]);
      await pumpEventQueue();

      final recorded = await repository.recordedValues(adj.id);

      expect(recorded.map((r) => r.name), ["Recent", "Gone", "Old"]);
      expect(recorded.map((r) => r.isDeleted), [false, true, false]);
      expect(recorded.map((r) => r.value), const [NumericalValue(3), NumericalValue(2), NumericalValue(1)]);
      expect(recorded.map((r) => r.recordId), [recent.id, gone.id, old.id]);
    });

    test("returns person attribute values", () async {
      final bike = Bike(name: "B", person: null);
      final attribute = NumericalAdjustment(name: "Weight", notes: null, unit: null);
      final person = Person(name: "P", adjustments: [attribute]);
      final setup = buildSetup(bike.id, personValues: {attribute.id: const NumericalValue(70)});
      await repository.addBikes([bike]);
      await repository.addPersons([person]);
      await repository.addSetups([setup]);
      await pumpEventQueue();

      final recorded = await repository.recordedValues(attribute.id);

      expect(recorded.map((r) => r.recordId), [setup.id]);
      expect(recorded.single.value, const NumericalValue(70));
    });

    test("falls back to the placeholder name for unnamed records", () async {
      final bike = Bike(name: "B", person: null);
      final adj = NumericalAdjustment(name: "Pressure", notes: null, unit: null);
      final live = buildSetup(bike.id, name: null, day: DateTime(2021), bikeValues: {adj.id: const NumericalValue(1)});
      final gone = buildSetup(bike.id, name: null, day: DateTime(2020), bikeValues: {adj.id: const NumericalValue(2)});
      await repository.addBikes([bike]);
      await repository.addComponents([buildFork(bike, adj)]);
      await repository.addSetups([live, gone]);
      await pumpEventQueue();
      await repository.removeSetups([gone]);
      await pumpEventQueue();

      final recorded = await repository.recordedValues(adj.id);

      expect(recorded.map((r) => r.name), [null, null]);
    });

    test("an unknown id returns an empty list", () async {
      expect(await repository.recordedValues("unknown"), isEmpty);
    });
  });

  group("AppRepository - Unit Conversions", () {
    late AppDatabase database;
    late AppRepository repository;

    const psi = KnownUnit(quantity: UnitQuantity.pressure, unitId: 'psi');
    const bar = KnownUnit(quantity: UnitQuantity.pressure, unitId: 'bar');
    const kg = KnownUnit(quantity: UnitQuantity.mass, unitId: 'kilograms');
    const lb = KnownUnit(quantity: UnitQuantity.mass, unitId: 'pounds');

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
    });

    tearDown(() async {
      await database.close();
    });

    Setup buildSetup(String bikeId, {String? personId, Map<String, AdjustmentValue>? bikeValues, Map<String, AdjustmentValue>? personValues}) => Setup(
      name: "Setup",
      tags: const {},
      datetime: DateTime(2020).toUtc(),
      datetimeLocal: DateTime(2020),
      bike: bikeId,
      person: personId,
      bikeAdjustmentValues: bikeValues ?? {},
      personAdjustmentValues: personValues ?? {},
    );

    test("editComponents with Convert rewrites setup values and bumps lastModified", () async {
      final bike = Bike(name: "B", person: null);
      final adj = NumericalAdjustment(name: "Pressure", notes: null, unit: psi, min: 0, max: 300);
      final component = Component(
        name: "Fork",
        componentType: ComponentType.fork,
        adjustments: [adj],
        installations: [Installation.sinceBeginning(parent: bike.id)],
      );
      final setup = buildSetup(bike.id, bikeValues: {adj.id: const NumericalValue(65.0)});

      await repository.addBikes([bike]);
      await repository.addComponents([component]);
      await repository.addSetups([setup]);
      await pumpEventQueue();

      // Age the setup so the lastModified bump is unambiguous despite
      // second-resolution timestamps (add + edit fall in the same second).
      await (database.update(database.setups)..where((t) => t.id.equals(setup.id)))
          .write(SetupsCompanion(lastModified: Value(DateTime(2000).toUtc())));
      await pumpEventQueue();
      final before = repository.setups[setup.id]!.lastModified;

      // Bounds are left as typed; only stored setup values convert.
      final convertedComponent = component.copyWith(adjustments: [adj.copyWith(unit: bar)]);
      await repository.editComponents(
        [convertedComponent],
        migrations: [ValueMigration(adj.id, const [ConvertUnitStep(psi, bar)])],
      );
      await pumpEventQueue();

      final value = repository.setups[setup.id]!.bikeAdjustmentValues[adj.id]! as NumericalValue;
      expect(value.value, closeTo(convertUnit(65.0, psi, bar), 1e-9));
      expect(repository.setups[setup.id]!.lastModified.isAfter(before), isTrue);
    });

    test("editComponents without migrations leaves setup values and lastModified untouched", () async {
      final bike = Bike(name: "B", person: null);
      final adj = NumericalAdjustment(name: "Pressure", notes: null, unit: psi);
      final component = Component(
        name: "Fork",
        componentType: ComponentType.fork,
        adjustments: [adj],
        installations: [Installation.sinceBeginning(parent: bike.id)],
      );
      final setup = buildSetup(bike.id, bikeValues: {adj.id: const NumericalValue(65.0)});

      await repository.addBikes([bike]);
      await repository.addComponents([component]);
      await repository.addSetups([setup]);
      await pumpEventQueue();

      final before = repository.setups[setup.id]!.lastModified;

      // "Keep numbers": unit changes but no migration staged.
      await repository.editComponents([component.copyWith(adjustments: [adj.copyWith(unit: bar)])]);
      await pumpEventQueue();

      expect(repository.setups[setup.id]!.bikeAdjustmentValues[adj.id], const NumericalValue(65.0));
      expect(repository.setups[setup.id]!.lastModified, before);
    });

    test("editPerson with Convert rewrites person adjustment values in setups", () async {
      final bike = Bike(name: "B", person: null);
      final padj = NumericalAdjustment(name: "Weight", notes: null, unit: kg, min: 0);
      final person = Person(name: "P", adjustments: [padj]);
      final setup = buildSetup(bike.id, personId: person.id, personValues: {padj.id: const NumericalValue(70.0)});

      await repository.addBikes([bike]);
      await repository.addPersons([person]);
      await repository.addSetups([setup]);
      await pumpEventQueue();

      await repository.editPerson(
        person.copyWith(adjustments: [padj.copyWith(unit: lb)]),
        migrations: [ValueMigration(padj.id, const [ConvertUnitStep(kg, lb)])],
      );
      await pumpEventQueue();

      final value = repository.setups[setup.id]!.personAdjustmentValues[padj.id]! as NumericalValue;
      expect(value.value, closeTo(convertUnit(70.0, kg, lb), 1e-9));
    });
  });

  group("AppRepository - Installations", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    final bike2 = Bike(name: "Bike #2", person: null);

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
    });

    tearDown(() async {
      await database.close();
    });

    test("view.installations excludes sinceBeginning", () async {
      final component = Component(
        name: "C1",
        installations: [
          Installation.sinceBeginning(parent: bike1.id),
          Installation(parent: bike1.id, dateTimeUTC: DateTime(2025).toUtc(), dateTimeLocal: DateTime(2025).toLocal()),
        ],
        componentType: ComponentType.fork,
      );

      await repository.addBikes([bike1]);
      await repository.addComponents([component]);
      await pumpEventQueue();

      expect(repository.view.installations.length, 1);
      expect(repository.view.installations.first.installation.dateTimeUTC, DateTime(2025).toUtc());
    });

    test("view.installations filters by selectedBike", () async {
      final component1 = Component(
        name: "C1",
        installations: [
          Installation(parent: bike1.id, dateTimeUTC: DateTime(2025).toUtc(), dateTimeLocal: DateTime(2025).toLocal()),
        ],
        componentType: ComponentType.fork,
      );
      final component2 = Component(
        name: "C2",
        installations: [
          Installation(parent: bike2.id, dateTimeUTC: DateTime(2025).toUtc(), dateTimeLocal: DateTime(2025).toLocal()),
        ],
        componentType: ComponentType.fork,
      );

      await repository.addBikes([bike1, bike2]);
      await repository.addComponents([component1, component2]);
      await pumpEventQueue();

      expect(repository.view.installations.length, 2);

      repository.filters.toggleBike(bike1.id);
      await pumpEventQueue();

      expect(repository.view.installations.length, 1);
      expect(repository.view.installations.first.component.name, "C1");
    });

    test("view.installations includes uninstallations for selectedBike", () async {
      final component = Component(
        name: "C1",
        installations: [
          Installation.sinceBeginning(parent: bike1.id),
          // Event 1: move from bike1 to bike2
          Installation(parent: bike2.id, dateTimeUTC: DateTime(2025, 1, 1).toUtc(), dateTimeLocal: DateTime(2025, 1, 1).toLocal()),
          // Event 2: move from bike2 to null (Archive)
          Installation(parent: null, dateTimeUTC: DateTime(2025, 1, 2).toUtc(), dateTimeLocal: DateTime(2025, 1, 2).toLocal()),
        ],
        componentType: ComponentType.fork,
      );

      await repository.addBikes([bike1, bike2]);
      await repository.addComponents([component]);
      await pumpEventQueue();

      // Without filter: 2 events (sinceBeginning is excluded)
      expect(repository.view.installations.length, 2);

      // Filter by bike1: should see Event 1 (origin is bike1)
      repository.filters.toggleBike(bike1.id);
      await pumpEventQueue();
      expect(repository.view.installations.length, 1);
      expect(repository.view.installations.first.originParent, bike1.id);
      expect(repository.view.installations.first.installation.parent, bike2.id);

      // Filter by bike2: should see Event 1 (target is bike2) AND Event 2 (origin is bike2)
      repository.filters.toggleBike(bike2.id); 
      await pumpEventQueue();
      expect(repository.view.installations.length, 2);
      expect(repository.view.installations.any((ci) => ci.originParent == bike1.id && ci.installation.parent == bike2.id), true);
      expect(repository.view.installations.any((ci) => ci.originParent == bike2.id && ci.installation.parent == null), true);
    });
  });

  group("AppRepository - Tasks", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    late Component component1;
    late TaskRule rule1;

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
      component1 = Component(
        name: "C1", 
        installations: [Installation.sinceBeginning(parent: bike1.id)], 
        componentType: ComponentType.fork, 
        adjustments: const []
      );
      rule1 = TaskRule(name: "Rule 1", association: ComponentTaskAssociation(component1.id), tags: const {});
    });

    tearDown(() async {
      await database.close();
    });

    test("openTaskCount updates when adding rule and entry", () async {
      await repository.addBikes([bike1]);
      await repository.addComponents([component1]);
      await repository.addTaskRules([rule1]);
      await pumpEventQueue();

      // Rule added, no entry -> open count should be 1
      expect(repository.view.openTaskRules.length, 1);
      expect(repository.view.openTaskRules.containsKey(rule1.id), true);

      final entry1 = TaskEntry(
        name: "Entry 1",
        dateTimeUTC: DateTime.now().toUtc(),
        dateTimeLocal: DateTime.now().toLocal(),
        taskRule: rule1.id,
        association: ComponentTaskAssociation(component1.id),
      );

      await repository.addTaskEntries([entry1]);
      await pumpEventQueue();

      // Entry added -> open count should be 0
      expect(repository.view.openTaskRules.length, 0);
      expect(repository.view.openTaskRules.containsKey(rule1.id), false);
    });

    test("addTaskEntries rolls back the batch when one insert fails", () async {
      await repository.addTaskRules([rule1]);
      await pumpEventQueue();

      final entry = TaskEntry(
        id: "duplicate-entry-id",
        name: "Entry",
        dateTimeUTC: DateTime.now().toUtc(),
        dateTimeLocal: DateTime.now(),
        taskRule: rule1.id,
      );

      await expectLater(
        repository.addTaskEntries([entry, entry.copyWith(name: "Duplicate")]),
        throwsA(anything),
      );
      await pumpEventQueue();

      expect(repository.taskEntries.containsKey(entry.id), false);
    });

    test("selecting a task tag narrows view.taskEntries immediately", () async {
      final tagged = TaskRule(name: "Tagged", tags: const {"service"});
      final plain = TaskRule(name: "Plain", tags: const {});
      TaskEntry entryFor(TaskRule rule) => TaskEntry(
        name: rule.name,
        dateTimeUTC: DateTime.now().toUtc(),
        dateTimeLocal: DateTime.now(),
        taskRule: rule.id,
      );
      final taggedEntry = entryFor(tagged);
      final plainEntry = entryFor(plain);

      await repository.addTaskRules([tagged, plain]);
      await pumpEventQueue();
      await repository.addTaskEntries([taggedEntry, plainEntry]);
      await pumpEventQueue();

      expect(repository.view.taskEntries.keys.toSet(), {taggedEntry.id, plainEntry.id});

      // No pump: the entries must follow their rules without waiting for a DB event.
      repository.filters.taskRule = TaskRuleFilter(tags: const {"service"});
      expect(repository.view.taskEntries.keys.toSet(), {taggedEntry.id});

      repository.filters.taskRule = TaskRuleFilter();
      expect(repository.view.taskEntries.keys.toSet(), {taggedEntry.id, plainEntry.id});
    });

    test("openTaskCount handles filtering by bike", () async {
      final bike2 = Bike(name: "Bike #2", person: null);
      final component2 = Component(
        name: "C2", 
        installations: [Installation.sinceBeginning(parent: bike2.id)], 
        componentType: ComponentType.fork, 
        adjustments: const []
      );
      final rule2 = TaskRule(name: "Rule 2", association: ComponentTaskAssociation(component2.id), tags: const {});

      await repository.addBikes([bike1, bike2]);
      await repository.addComponents([component1, component2]);
      await repository.addTaskRules([rule1, rule2]);
      await pumpEventQueue();

      expect(repository.view.openTaskRules.length, 2);

      // Filter by bike1
      repository.filters.toggleBike(bike1.id);
      await pumpEventQueue();

      expect(repository.view.openTaskRules.length, 1);
      expect(repository.view.openTaskRules.containsKey(rule1.id), true);
      expect(repository.view.openTaskRules.containsKey(rule2.id), false);
    });

    test("toDoTaskRules sorts by status, then priority, then progress", () async {
      final ruleLow = TaskRule(name: "Low", priority: TaskPriority.low, tags: const {});
      final ruleHigh = TaskRule(name: "High", priority: TaskPriority.high, tags: const {});
      final ruleMedium = TaskRule(name: "Medium", priority: TaskPriority.medium, tags: const {});
      final ruleCritical = TaskRule(name: "Critical", priority: TaskPriority.critical, tags: const {});

      await repository.addTaskRules([ruleLow, ruleHigh, ruleMedium, ruleCritical]);
      await pumpEventQueue();

      final toDo = repository.openTaskRules;
      expect(toDo.length, 4);

      // Since all have the same status (Due, because interval is null) and progress (0.0),
      // they should be sorted by priority (Critical > High > Medium > Low)
      expect(toDo[0].rule.name, "Critical");
      expect(toDo[1].rule.name, "High");
      expect(toDo[2].rule.name, "Medium");
      expect(toDo[3].rule.name, "Low");
    });

    test("toDoTaskRules prioritizes severity over fine-grained urgency within a status bucket", () async {
      // Regression test: Critical trigger-less task (due, progress 0.0) should rank above
      // Low-priority task that's genuinely due (progress >= 1.0)
      final ruleCriticalNoTrigger = TaskRule(
        name: "Critical (no trigger)",
        priority: TaskPriority.critical,
        tags: const {},
      );
      final ruleLowDue = TaskRule(
        name: "Low (due)",
        priority: TaskPriority.low,
        tags: const {},
        interval: DateTimeThreshold(DateTime.now().subtract(const Duration(hours: 1))),
      );

      await repository.addTaskRules([ruleCriticalNoTrigger, ruleLowDue]);
      await pumpEventQueue();

      final toDo = repository.openTaskRules;
      expect(toDo.length, 2);

      // Both should be in the "due" bucket; Critical should sort first despite having lower progress
      expect(toDo[0].rule.name, "Critical (no trigger)");
      expect(toDo[0].status.type, TaskStatusType.due);
      expect(toDo[0].status.progress, 0.0);
      expect(toDo[1].rule.name, "Low (due)");
      expect(toDo[1].status.type, TaskStatusType.due);
      expect(toDo[1].status.progress > 1.0, true); // Progress > 1.0 for the interval-based due task
    });

    test("openTaskRulesStatusType returns the aggregated highest priority status", () async {
      // 1. Initially empty: should be completed
      expect(repository.openTaskRulesStatusType, TaskStatusType.completed);

      // 2. Add an upcoming task
      final upcomingRule = TaskRule(
        name: "Upcoming",
        tags: const {},
        interval: const DurationThreshold(Duration(days: 30000)), // ~82 years
      );
      await repository.addTaskRules([upcomingRule]);
      await pumpEventQueue();
      expect(repository.openTaskRulesStatusType, TaskStatusType.upcoming);

      // 3. Add a due task (due > upcoming)
      final dueRule = TaskRule(
        name: "Due",
        tags: const {},
      );
      await repository.addTaskRules([dueRule]);
      await pumpEventQueue();
      expect(repository.openTaskRulesStatusType, TaskStatusType.due);

      // 4. Add an overdue task (overdue > due > upcoming)
      final overdueRule = TaskRule(
        name: "Overdue",
        tags: const {},
        interval: const DurationThreshold(Duration(days: 10)),
      );
      await repository.addTaskRules([overdueRule]);
      await pumpEventQueue();
      expect(repository.openTaskRulesStatusType, TaskStatusType.overdue);

      // 5. Complete/remove uncompleted tasks and verify we go back down
      await repository.removeTaskRules([overdueRule, dueRule]);
      await pumpEventQueue();
      expect(repository.openTaskRulesStatusType, TaskStatusType.upcoming);
    });

    test("task list projections separate actionable and upcoming rules deterministically", () async {
      final now = DateTime.now();
      final overdue = TaskRule(
        id: "overdue",
        name: "Overdue",
        priority: TaskPriority.low,
        tags: const {},
        interval: DateTimeThreshold(now.subtract(const Duration(days: 4))),
      );
      final dueCritical = TaskRule(
        id: "due-critical",
        name: "Due critical",
        priority: TaskPriority.critical,
        tags: const {},
      );
      final dueLow = TaskRule(
        id: "due-low",
        name: "Due low",
        priority: TaskPriority.low,
        tags: const {},
      );
      final upcomingNear = TaskRule(
        id: "upcoming-near",
        name: "Upcoming near",
        priority: TaskPriority.low,
        tags: const {},
        interval: DateTimeThreshold(now.add(const Duration(days: 1))),
      );
      final upcomingFar = TaskRule(
        id: "upcoming-far",
        name: "Upcoming far",
        priority: TaskPriority.critical,
        tags: const {},
        interval: DateTimeThreshold(now.add(const Duration(days: 3))),
      );

      expect(repository.actionableTaskRules, isEmpty);
      expect(repository.upcomingTaskRules, isEmpty);
      expect(repository.actionableTaskRulesCount, 0);
      expect(repository.worstActionableTaskStatus, isNull);

      await repository.addTaskRules([dueLow, upcomingFar, dueCritical, upcomingNear, overdue]);
      await pumpEventQueue();

      expect(
        repository.actionableTaskRules.map((taskRule) => taskRule.rule.id),
        [overdue.id, dueCritical.id, dueLow.id],
      );
      expect(
        repository.upcomingTaskRules.map((taskRule) => taskRule.rule.id),
        [upcomingNear.id, upcomingFar.id],
      );
      expect(repository.actionableTaskRulesCount, 3);
      expect(repository.worstActionableTaskStatus, TaskStatusType.overdue);
    });

    test("recurring rules become upcoming while completed one-off rules stay completed", () async {
      final recurring = TaskRule(
        name: "Recurring",
        tags: const {},
        interval: const DurationThreshold(Duration(days: 30)),
      );
      final oneOff = TaskRule(name: "One-off", tags: const {}, repeat: false);
      final completedAt = DateTime.now();

      await repository.addTaskRules([recurring, oneOff]);
      await pumpEventQueue();
      await repository.addTaskEntries([
        TaskEntry(
          name: recurring.name,
          dateTimeUTC: completedAt.toUtc(),
          dateTimeLocal: completedAt,
          taskRule: recurring.id,
        ),
        TaskEntry(
          name: oneOff.name,
          dateTimeUTC: completedAt.toUtc(),
          dateTimeLocal: completedAt,
          taskRule: oneOff.id,
        ),
      ]);
      await pumpEventQueue();

      expect(repository.upcomingTaskRules.map((taskRule) => taskRule.rule.id), [recurring.id]);
      expect(repository.completedTaskRules.map((taskRule) => taskRule.rule.id), [oneOff.id]);
      expect(repository.actionableTaskRules, isEmpty);
    });

    test("scope query ignores priority and tag narrowing but honors selected bike", () async {
      final bike2 = Bike(name: "Bike #2", person: null);
      final bike1Rule = TaskRule(
        name: "Bike 1 due",
        association: BikeTaskAssociation(bike1.id),
        priority: TaskPriority.critical,
        tags: const {"service"},
      );
      final bike2Rule = TaskRule(name: "Bike 2 due", association: BikeTaskAssociation(bike2.id), tags: const {"other"});

      await repository.addBikes([bike1, bike2]);
      await repository.addTaskRules([bike1Rule, bike2Rule]);
      await pumpEventQueue();
      repository.filters.toggleBike(bike1.id);
      repository.filters.taskRule = TaskRuleFilter(
        priorities: TaskPriority.values.toSet()..remove(TaskPriority.critical),
      );
      await pumpEventQueue();

      expect(repository.filters.taskRule.hasActivePriorities, isTrue);
      expect(repository.filters.taskRule.tags, isEmpty);
      expect(repository.filters.taskRule.isActive, isTrue);
      expect(repository.actionableTaskRules, isEmpty);
      expect(repository.hasScopeActionableTaskRules, isTrue);

      repository.filters.taskRule = TaskRuleFilter(tags: const {"other"});
      await pumpEventQueue();

      expect(repository.filters.taskRule.hasActivePriorities, isFalse);
      expect(repository.filters.taskRule.tags, {"other"});
      expect(repository.filters.taskRule.isActive, isTrue);
      expect(repository.actionableTaskRules, isEmpty);
      expect(repository.hasScopeActionableTaskRules, isTrue);

      repository.filters.toggleBike(bike2.id);
      await pumpEventQueue();
      expect(repository.actionableTaskRules.map((taskRule) => taskRule.rule.id), [bike2Rule.id]);
    });
  });

  group("AppRepository - Archive", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    late Component component1;

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
      component1 = Component(
        name: "C1",
        installations: [Installation.sinceBeginning(parent: bike1.id)],
        componentType: ComponentType.fork,
        adjustments: const [],
      );
    });

    tearDown(() async {
      await database.close();
    });

    test("archiveComponent removes from view.components and adds to archivedComponents", () async {
      await repository.addBikes([bike1]);
      await repository.addComponents([component1]);
      await pumpEventQueue();

      expect(repository.view.components.containsKey(component1.id), isTrue);
      expect(repository.archivedComponents.containsKey(component1.id), isFalse);

      final comp = repository.components[component1.id]!;
      await repository.archiveComponent(comp);
      await pumpEventQueue();

      expect(repository.view.components.containsKey(component1.id), isFalse);
      expect(repository.archivedComponents.containsKey(component1.id), isTrue);
      expect(repository.archivedComponents[component1.id]!.isArchived, isTrue);
    });

    test("unarchiveComponent removes the Archival event and restores prior state", () async {
      await repository.addBikes([bike1]);
      await repository.addComponents([component1]);
      await pumpEventQueue();

      final comp = repository.components[component1.id]!;
      await repository.archiveComponent(comp);
      await pumpEventQueue();

      expect(repository.archivedComponents.containsKey(component1.id), isTrue);

      final archived = repository.archivedComponents[component1.id]!;
      await repository.unarchiveComponent(archived);
      await pumpEventQueue();

      // No longer archived.
      expect(repository.archivedComponents.containsKey(component1.id), isFalse);

      // Archival event has been removed — state is restored to before archiving.
      final unarchived = repository.components[component1.id]!;
      expect(unarchived.isArchived, isFalse);
      expect(unarchived.installations.whereType<Archival>(), isEmpty);

      // component1 started with sinceBeginning(bike1) → restored to on-bike.
      expect(unarchived.parentId, bike1.id);
    });

    test("task rule for archived component is hidden from view.openTaskRules", () async {
      final rule = TaskRule(
        name: "Rule 1",
        association: ComponentTaskAssociation(component1.id),
        tags: const {},
      );

      await repository.addBikes([bike1]);
      await repository.addComponents([component1]);
      await repository.addTaskRules([rule]);
      await pumpEventQueue();

      expect(repository.view.openTaskRules.containsKey(rule.id), isTrue);
      expect(repository.actionableTaskRules.map((taskRule) => taskRule.rule.id), [rule.id]);
      expect(repository.hasScopeActionableTaskRules, isTrue);

      final comp = repository.components[component1.id]!;
      await repository.archiveComponent(comp);
      await pumpEventQueue();

      expect(repository.view.openTaskRules.containsKey(rule.id), isFalse);
      expect(repository.actionableTaskRules, isEmpty);
      expect(repository.hasScopeActionableTaskRules, isFalse);
    });
  });

  group("AppRepository - resolveSetupId", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    final bike2 = Bike(name: "Bike #2", person: null);

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
    });

    tearDown(() async {
      await database.close();
    });

    Setup buildSetup(String bikeId, DateTime datetime) => Setup(
      name: "Setup",
      tags: const {},
      datetime: datetime.toUtc(),
      datetimeLocal: datetime.toLocal(),
      bike: bikeId,
      person: null,
      bikeAdjustmentValues: const {},
      personAdjustmentValues: const {},
    );

    test("returns null when the bike has no setups", () async {
      await repository.addBikes([bike1]);
      await pumpEventQueue();

      expect(repository.resolveSetupId(bikeId: bike1.id, atUtc: DateTime(2025).toUtc()), isNull);
    });

    test("returns null when atUtc precedes every setup", () async {
      final setup = buildSetup(bike1.id, DateTime(2025, 6, 1));
      await repository.addBikes([bike1]);
      await repository.addSetups([setup]);
      await pumpEventQueue();

      expect(repository.resolveSetupId(bikeId: bike1.id, atUtc: DateTime(2025, 1, 1).toUtc()), isNull);
    });

    test("returns the setup on an exact timestamp match", () async {
      final setup = buildSetup(bike1.id, DateTime(2025, 6, 1));
      await repository.addBikes([bike1]);
      await repository.addSetups([setup]);
      await pumpEventQueue();

      expect(repository.resolveSetupId(bikeId: bike1.id, atUtc: DateTime(2025, 6, 1).toUtc()), setup.id);
    });

    test("returns the latest setup at or before atUtc", () async {
      final early = buildSetup(bike1.id, DateTime(2025, 1, 1));
      final middle = buildSetup(bike1.id, DateTime(2025, 6, 1));
      final late_ = buildSetup(bike1.id, DateTime(2025, 12, 1));
      await repository.addBikes([bike1]);
      await repository.addSetups([late_, early, middle]);
      await pumpEventQueue();

      // Between middle and late_ -> middle.
      expect(repository.resolveSetupId(bikeId: bike1.id, atUtc: DateTime(2025, 9, 1).toUtc()), middle.id);
      // After all -> the latest.
      expect(repository.resolveSetupId(bikeId: bike1.id, atUtc: DateTime(2026, 1, 1).toUtc()), late_.id);
      // Exactly on the earliest -> earliest.
      expect(repository.resolveSetupId(bikeId: bike1.id, atUtc: DateTime(2025, 1, 1).toUtc()), early.id);
    });

    test("resolves independently per bike", () async {
      final setup1 = buildSetup(bike1.id, DateTime(2025, 1, 1));
      final setup2 = buildSetup(bike2.id, DateTime(2025, 6, 1));
      await repository.addBikes([bike1, bike2]);
      await repository.addSetups([setup1, setup2]);
      await pumpEventQueue();

      final at = DateTime(2025, 12, 1).toUtc();
      expect(repository.resolveSetupId(bikeId: bike1.id, atUtc: at), setup1.id);
      expect(repository.resolveSetupId(bikeId: bike2.id, atUtc: at), setup2.id);
      // bike2's setup postdates this instant.
      expect(repository.resolveSetupId(bikeId: bike2.id, atUtc: DateTime(2025, 3, 1).toUtc()), isNull);
    });

    test("returns one of the matching setups when timestamps are identical", () async {
      final at = DateTime(2025, 6, 1);
      final a = buildSetup(bike1.id, at);
      final b = buildSetup(bike1.id, at);
      await repository.addBikes([bike1]);
      await repository.addSetups([a, b]);
      await pumpEventQueue();

      // Tie-break is unspecified, but it must land on an exact match, not null.
      final resolved = repository.resolveSetupId(bikeId: bike1.id, atUtc: at.toUtc());
      expect(resolved, anyOf(a.id, b.id));
    });
  });

  group("AppRepository - Map positions", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    final bike2 = Bike(name: "Bike #2", person: null);

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
    });

    tearDown(() async {
      await database.close();
    });

    Setup buildSetup(String bikeId, {ContextPosition? position}) => Setup(
      name: "Setup",
      tags: const {},
      datetime: DateTime(2025, 6, 1).toUtc(),
      datetimeLocal: DateTime(2025, 6, 1).toLocal(),
      bike: bikeId,
      person: null,
      bikeAdjustmentValues: const {},
      personAdjustmentValues: const {},
      position: position,
    );

    StravaActivity buildActivity(int id, {double? lat, double? lon}) => StravaActivity(
      id: id,
      name: "Ride $id",
      athlete: 1,
      sportType: SportType.Ride,
      startDate: DateTime(2025, 6, 1).toUtc(),
      startDateLocal: DateTime(2025, 6, 1).toLocal(),
      gearId: "gear_1",
      startLat: lat,
      startLon: lon,
      distance: null,
      totalElevationGain: null,
      movingTime: Duration.zero,
      elapsedTime: Duration.zero,
    );

    test("hasSetupsWithPosition is false without any positioned setup", () async {
      await repository.addBikes([bike1]);
      await repository.addSetups([buildSetup(bike1.id)]);
      await pumpEventQueue();

      expect(repository.hasSetupsWithPosition, false);
    });

    test("hasSetupsWithPosition ignores a half-recorded position", () async {
      await repository.addBikes([bike1]);
      await repository.addSetups([buildSetup(bike1.id, position: const ContextPosition(latitude: 44.16))]);
      await pumpEventQueue();

      expect(repository.hasSetupsWithPosition, false);
    });

    test("hasSetupsWithPosition ignores the selected bike", () async {
      await repository.addBikes([bike1, bike2]);
      await repository.addSetups([
        buildSetup(bike1.id, position: const ContextPosition(latitude: 44.16, longitude: 8.34)),
      ]);
      await pumpEventQueue();
      repository.filters.toggleBike(bike2.id);
      await pumpEventQueue();

      expect(repository.view.setups.isEmpty, true);
      expect(repository.hasSetupsWithPosition, true);
    });

    test("hasSetupsWithPosition drops a removed setup", () async {
      final setup = buildSetup(bike1.id, position: const ContextPosition(latitude: 44.16, longitude: 8.34));
      await repository.addBikes([bike1]);
      await repository.addSetups([setup]);
      await pumpEventQueue();

      expect(repository.hasSetupsWithPosition, true);

      await repository.removeSetups([setup]);
      await pumpEventQueue();

      expect(repository.hasSetupsWithPosition, false);
    });

    test("hasFeedbacksWithPosition needs a full position and drops a removed feedback", () async {
      RideFeedback feedbackAt(ContextPosition position) => RideFeedback(
        bike: bike1.id,
        setupId: 'setup',
        dateTimeUTC: DateTime(2025, 6, 1).toUtc(),
        dateTimeLocal: DateTime(2025, 6, 1),
        position: position,
      );
      final positioned = feedbackAt(const ContextPosition(latitude: 44.16, longitude: 8.34));
      await repository.addBikes([bike1]);
      await repository.addFeedbacks([feedbackAt(const ContextPosition(latitude: 44.16))]);
      await pumpEventQueue();

      expect(repository.hasFeedbacksWithPosition, false);

      await repository.addFeedbacks([positioned]);
      await pumpEventQueue();

      expect(repository.hasFeedbacksWithPosition, true);

      await repository.removeFeedbacks([positioned]);
      await pumpEventQueue();

      expect(repository.hasFeedbacksWithPosition, false);
    });

    test("hasStravaActivitiesWithPosition ignores the selected bike", () async {
      await repository.addBikes([bike1, bike2]);
      await repository.setStravaActivities([buildActivity(1, lat: 44.16, lon: 8.34)]);
      await pumpEventQueue();
      repository.filters.toggleBike(bike2.id);
      await pumpEventQueue();

      expect(await repository.getFilteredStravaActivitiesWithPosition(), isEmpty);
      expect(await repository.hasStravaActivitiesWithPosition(), true);
    });

    test("getFilteredStravaActivitiesWithPosition follows the selected bike's gear", () async {
      final linked = Bike(name: "Linked", person: null, stravaGear: "gear_1");
      final otherGear = Bike(name: "Other gear", person: null, stravaGear: "gear_2");
      await repository.addBikes([linked, otherGear]);
      await repository.setStravaActivities([buildActivity(1, lat: 44.16, lon: 8.34)]);
      await pumpEventQueue();

      repository.filters.toggleBike(linked.id);
      expect((await repository.getFilteredStravaActivitiesWithPosition()).map((a) => a.id), [1]);

      repository.filters.toggleBike(otherGear.id);
      expect(await repository.getFilteredStravaActivitiesWithPosition(), isEmpty);
    });

    test("hasStravaActivitiesWithPosition is false without coordinates", () async {
      await repository.setStravaActivities([buildActivity(1)]);
      await pumpEventQueue();

      expect(await repository.hasStravaActivitiesWithPosition(), false);
    });
  });

  group("AppRepository - Feedback", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike1 = Bike(name: "Bike #1", person: null);
    final bike2 = Bike(name: "Bike #2", person: null);
    const grade = EndAspect(FeedbackEnd.front, FeedbackAttribute.comfort);

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
      await repository.addBikes([bike1, bike2]);
    });

    tearDown(() async {
      await repository.disposeAndAwaitCancellation();
      await database.close();
    });

    Setup buildSetup(DateTime datetime, {Bike? bike, String? testSessionId}) => Setup(
      name: "Setup",
      tags: const {},
      datetime: datetime.toUtc(),
      datetimeLocal: datetime,
      bike: (bike ?? bike1).id,
      person: null,
      bikeAdjustmentValues: const {},
      personAdjustmentValues: const {},
      testSessionId: testSessionId,
    );

    RideFeedback buildFeedback(
      DateTime at, {
      required String setupId,
      Bike? bike,
      Set<FeedbackObservation>? observations,
      Set<FeedbackComparison>? comparisons,
    }) => RideFeedback(
      bike: (bike ?? bike1).id,
      setupId: setupId,
      dateTimeUTC: at.toUtc(),
      dateTimeLocal: at,
      observations: observations,
      comparisons: comparisons,
    );

    TestSession buildSession({
      Bike? bike,
      DateTime? startedAt,
      DateTime? endedAt,
      Map<String, AdjustmentValue>? locks,
    }) {
      final started = startedAt ?? DateTime(2026, 6, 1);
      return TestSession(
        bike: (bike ?? bike1).id,
        adjustmentIds: const ["dial"],
        lockEvents: TestSessionLockEvent.lockedAt(locks ?? const {}, atUTC: started, atLocal: started),
        startedAtUTC: started.toUtc(),
        startedAtLocal: started,
        endedAtUTC: endedAt?.toUtc(),
        endedAtLocal: endedAt,
      );
    }

    test("addFeedbacks stores the observations and comparisons", () async {
      final reference = buildSetup(DateTime(2026, 5, 1));
      final setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([reference, setup]);
      final feedback = buildFeedback(
        DateTime(2026, 6, 2),
        setupId: setup.id,
        observations: {const FeedbackObservation.flag(IssueKey(FeedbackEnd.front, FeedbackAttribute.comfort))},
        comparisons: {
          FeedbackComparison(referenceSetupId: reference.id, aspect: const OverallAspect(), outcome: 2),
          FeedbackComparison(referenceSetupId: reference.id, aspect: grade, outcome: -1),
        },
      );

      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();

      expect(repository.feedbacks[feedback.id]?.observations, feedback.observations);
      expect(repository.feedbacks[feedback.id]?.comparisons, feedback.comparisons);
    });

    test("addFeedbacks rolls back the batch when one insert fails", () async {
      final setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([setup]);
      final feedback = buildFeedback(DateTime(2026, 6, 2), setupId: setup.id);

      await expectLater(repository.addFeedbacks([feedback, feedback]), throwsA(anything));
      await pumpEventQueue();

      expect(repository.feedbacks, isEmpty);
    });

    test("editFeedback replaces the children as a whole", () async {
      final reference = buildSetup(DateTime(2026, 5, 1));
      final setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([reference, setup]);
      final feedback = buildFeedback(
        DateTime(2026, 6, 2),
        setupId: setup.id,
        observations: {const FeedbackObservation.flag(IssueKey(FeedbackEnd.front, FeedbackAttribute.grip))},
        comparisons: {FeedbackComparison(referenceSetupId: reference.id, aspect: const OverallAspect(), outcome: 1)},
      );
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();

      await repository.editFeedback(
        feedback.copyWith(
          notes: "Better",
          observations: {const FeedbackObservation.flag(NoIssueKey())},
          comparisons: <FeedbackComparison>{},
        ),
      );
      await pumpEventQueue();

      final stored = repository.feedbacks[feedback.id]!;
      expect(stored.notes, "Better");
      expect(stored.observations, {const FeedbackObservation.flag(NoIssueKey())});
      expect(stored.comparisons, isEmpty);
    });

    test("removeFeedbacks and restoreFeedbacks keep the children", () async {
      final reference = buildSetup(DateTime(2026, 5, 1));
      final setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([reference, setup]);
      final feedback = buildFeedback(
        DateTime(2026, 6, 2),
        setupId: setup.id,
        observations: {const FeedbackObservation.flag(NoIssueKey())},
        comparisons: {FeedbackComparison(referenceSetupId: reference.id, aspect: const OverallAspect(), outcome: 1)},
      );
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();

      await repository.removeFeedbacks([feedback]);
      await pumpEventQueue();
      expect(repository.feedbacks, isEmpty);
      expect(repository.deletedFeedbacks.map((f) => f.id), [feedback.id]);
      expect(repository.deletedFeedbacks.single.comparisons, feedback.comparisons);

      await repository.restoreFeedbacks(repository.deletedFeedbacks);
      await pumpEventQueue();
      expect(repository.deletedFeedbacks, isEmpty);
      expect(repository.feedbacks[feedback.id]?.observations, feedback.observations);
      expect(repository.feedbacks[feedback.id]?.comparisons, feedback.comparisons);
    });

    test("a setup inserted between a setup and its feedback re-resolves the feedback (drift)", () async {
      final early = buildSetup(DateTime(2026, 5, 1));
      final late_ = buildSetup(DateTime(2026, 7, 1));
      await repository.addSetups([early, late_]);
      final feedback = buildFeedback(DateTime(2026, 6, 15), setupId: early.id);
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();

      expect(repository.resolvedSetupIdFor(feedback), early.id);
      expect(repository.resolvedSetupFor(feedback)?.id, early.id);
      expect(repository.hasSetupDrift(feedback), false);
      expect(repository.feedbacksForSetup(early.id).map((f) => f.id), [feedback.id]);

      final between = buildSetup(DateTime(2026, 6, 10));
      await repository.addSetups([between]);
      await pumpEventQueue();

      expect(repository.resolvedSetupIdFor(feedback), between.id);
      expect(repository.hasSetupDrift(feedback), true);
      expect(repository.feedbacksForSetup(early.id), isEmpty);
      expect(repository.feedbacksForSetup(between.id).map((f) => f.id), [feedback.id]);
      expect(repository.feedbacks[feedback.id]?.setupId, early.id, reason: "the stored setupId is write-once");
    });

    test("a feedback before every setup resolves to nothing and has no drift", () async {
      final setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([setup]);
      final feedback = buildFeedback(DateTime(2026, 5, 1), setupId: setup.id);
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();

      expect(repository.resolvedSetupIdFor(feedback), isNull);
      expect(repository.resolvedSetupFor(feedback), isNull);
      expect(repository.hasSetupDrift(feedback), false);
    });

    test("feedbacksForSetup lists the newest feedback first and ignores other bikes", () async {
      final setup = buildSetup(DateTime(2026, 5, 1));
      final otherBikeSetup = buildSetup(DateTime(2026, 5, 1), bike: bike2);
      await repository.addSetups([setup, otherBikeSetup]);
      final older = buildFeedback(DateTime(2026, 6, 1), setupId: setup.id);
      final newer = buildFeedback(DateTime(2026, 6, 5), setupId: setup.id);
      final otherBike = buildFeedback(DateTime(2026, 6, 3), setupId: otherBikeSetup.id, bike: bike2);
      await repository.addFeedbacks([older, newer, otherBike]);
      await pumpEventQueue();

      expect(repository.feedbacksForSetup(setup.id).map((f) => f.id), [newer.id, older.id]);
      expect(repository.feedbacksForSetup(otherBikeSetup.id).map((f) => f.id), [otherBike.id]);
      expect(repository.feedbacksForSetup("unknown"), isEmpty);
    });

    test("rankFor and openIssuesFor follow re-resolution after a setup insert", () async {
      final reference = buildSetup(DateTime(2026, 5, 1));
      final setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([reference, setup]);
      final feedback = buildFeedback(
        DateTime(2026, 6, 15),
        setupId: setup.id,
        observations: {const FeedbackObservation.flag(IssueKey(FeedbackEnd.front, FeedbackAttribute.comfort))},
        comparisons: {FeedbackComparison(referenceSetupId: reference.id, aspect: const OverallAspect(), outcome: 2)},
      );
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();

      expect(repository.rankFor(setup.id)?.rank, 1);
      expect(repository.rankFor(reference.id)?.rank, 2);
      expect(repository.openIssuesFor(setup.id)?.issues.map((i) => i.aspect), [feedback.issues.single.aspect]);
      expect(repository.openIssuesFor(reference.id), isNull);

      final between = buildSetup(DateTime(2026, 6, 10));
      await repository.addSetups([between]);
      await pumpEventQueue();

      expect(repository.rankFor(setup.id), isNull);
      expect(repository.rankFor(between.id)?.rank, 1);
      expect(repository.openIssuesFor(setup.id), isNull);
      expect(repository.openIssuesFor(between.id)?.feedbackId, feedback.id);
    });

    test("setupsInSession lists the runs in chronological order", () async {
      final session = buildSession();
      await repository.addTestSessions([session]);
      final run2 = buildSetup(DateTime(2026, 6, 1, 11), testSessionId: session.id);
      final run1 = buildSetup(DateTime(2026, 6, 1, 10), testSessionId: session.id);
      final unrelated = buildSetup(DateTime(2026, 6, 1, 9));
      await repository.addSetups([run2, unrelated, run1]);
      await pumpEventQueue();

      expect(repository.setupsInSession(session.id).map((s) => s.id), [run1.id, run2.id]);
      expect(repository.setupsInSession("unknown"), isEmpty);
    });

    group("progressFor", () {
      Setup buildRun(TestSession session, int hour, int clicks) => Setup(
        name: "Run",
        tags: const {},
        datetime: DateTime(2026, 6, 1, hour).toUtc(),
        datetimeLocal: DateTime(2026, 6, 1, hour),
        bike: bike1.id,
        person: null,
        bikeAdjustmentValues: {"dial": StepValue(clicks)},
        personAdjustmentValues: const {},
        testSessionId: session.id,
      );

      TestSession buildMethodSession(TestSessionMethod? method, {DateTime? endedAt}) => TestSession(
        bike: bike1.id,
        method: method,
        adjustmentIds: const ["dial"],
        startedAtUTC: DateTime(2026, 6, 1).toUtc(),
        startedAtLocal: DateTime(2026, 6, 1),
        endedAtUTC: endedAt?.toUtc(),
        endedAtLocal: endedAt,
      );

      setUp(() async {
        await repository.addComponents([
          Component(
            name: "Fork",
            installations: [Installation.sinceBeginning(parent: bike1.id)],
            componentType: ComponentType.fork,
            adjustments: [
              StepAdjustment(
                id: "dial",
                name: "Rebound",
                notes: null,
                unit: null,
                min: 0,
                max: 20,
                step: 1,
                visualization: StepAdjustmentVisualization.slider,
              ),
            ],
          ),
        ]);
      });

      test("follows the runs and their feedback, and goes with the session", () async {
        final session = buildMethodSession(const OrthogonalArray());
        await repository.addTestSessions([session]);
        final run1 = buildRun(session, 10, 10);
        await repository.addSetups([run1]);
        await pumpEventQueue();
        // One knob: two pattern runs and the confirmation.
        expect(
          repository.progressFor(session.id),
          const SessionProgress(ridden: 1, pending: true, left: 3, maxLeft: 3),
        );

        await repository.addFeedbacks([buildFeedback(DateTime(2026, 6, 1, 10, 30), setupId: run1.id)]);
        await pumpEventQueue();
        expect(repository.progressFor(session.id), const SessionProgress.exact(ridden: 1, left: 3));

        await repository.addSetups([buildRun(session, 11, 15)]);
        await pumpEventQueue();
        expect(
          repository.progressFor(session.id),
          const SessionProgress(ridden: 2, pending: true, left: 2, maxLeft: 2),
        );

        await repository.removeTestSessions([session]);
        await pumpEventQueue();
        expect(repository.progressFor(session.id), isNull);
      });

      test("nothing for a free session, an ended session or one without runs", () async {
        final free = buildMethodSession(null);
        final ended = buildMethodSession(const PatternSearch(), endedAt: DateTime(2026, 6, 1, 12));
        final empty = buildMethodSession(const PatternSearch());
        await repository.addTestSessions([free, ended, empty]);
        await repository.addSetups([buildRun(free, 10, 10), buildRun(ended, 11, 10)]);
        await pumpEventQueue();

        expect(repository.progressFor(free.id), isNull);
        expect(repository.progressFor(ended.id), isNull);
        expect(repository.progressFor(empty.id), isNull);
        expect(repository.progressFor("unknown"), isNull);
      });
    });

    test("runningSessionFor returns the latest started session that has not ended", () async {
      final ended = buildSession(startedAt: DateTime(2026, 6, 3), endedAt: DateTime(2026, 6, 3, 12));
      final earlier = buildSession(startedAt: DateTime(2026, 6, 1));
      final later = buildSession(startedAt: DateTime(2026, 6, 2));
      final otherBike = buildSession(bike: bike2, startedAt: DateTime(2026, 6, 4));
      await repository.addTestSessions([ended, earlier, later, otherBike]);
      await pumpEventQueue();

      expect(repository.runningSessionFor(bike1.id)?.id, later.id);
      expect(repository.runningSessionFor(bike2.id)?.id, otherBike.id);

      await repository.endTestSession(later);
      await repository.endTestSession(earlier);
      await pumpEventQueue();
      expect(repository.runningSessionFor(bike1.id), isNull);
    });

    test("endTestSession ends the session", () async {
      final session = buildSession();
      await repository.addTestSessions([session]);
      await pumpEventQueue();

      final endedAt = DateTime(2026, 6, 1, 15);
      await repository.endTestSession(session, at: endedAt);
      await pumpEventQueue();

      final ended = repository.testSessions[session.id]!;
      expect(ended.isRunning, false);
      expect(ended.endedAtUTC, endedAt.toUtc());
      expect(ended.endedAtLocal, endedAt);
    });

    test("removeTestSessions and restoreTestSessions", () async {
      final session = buildSession();
      await repository.addTestSessions([session]);
      await pumpEventQueue();

      await repository.removeTestSessions([session]);
      await pumpEventQueue();
      expect(repository.testSessions, isEmpty);
      expect(repository.deletedTestSessions.map((s) => s.id), [session.id]);

      await repository.restoreTestSessions(repository.deletedTestSessions);
      await pumpEventQueue();
      expect(repository.deletedTestSessions, isEmpty);
      expect(repository.testSessions.keys, [session.id]);
    });

    test("locks stay unresolved until the knob's component is known", () async {
      final session = buildSession(locks: const {"dial": UnresolvedValue("true")});
      await repository.addTestSessions([session]);
      await pumpEventQueue();
      expect(repository.testSessions[session.id]?.locks["dial"], isA<UnresolvedValue>());

      await repository.addComponents([
        Component(
          name: "Fork",
          installations: [Installation.sinceBeginning(parent: bike1.id)],
          componentType: ComponentType.fork,
          adjustments: [BooleanAdjustment(id: "dial", name: "Lockout", notes: null, unit: null)],
        ),
      ]);
      await pumpEventQueue();

      expect(repository.testSessions[session.id]?.locks["dial"], const BooleanValue(true));
    });

    test("lastModified and firstEntryDay cover feedbacks and sessions", () async {
      final setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([setup]);
      await pumpEventQueue();
      final feedback = buildFeedback(DateTime(2026, 5, 20), setupId: setup.id);
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();

      expect(repository.firstEntryDay, DateTime(2026, 5, 20));

      await repository.addTestSessions([buildSession()]);
      await pumpEventQueue();
      expect(repository.lastModified, repository.testSessions.values.single.lastModified);
    });

    test("weatherBounds span the weather of setups and feedbacks", () async {
      expect(repository.weatherBounds, WeatherBounds.empty);

      ContextWeather weather(double temperature, double precipitation) => ContextWeather(
        currentDateTime: DateTime.utc(2026, 6),
        currentTemperature: temperature,
        dayAccumulatedPrecipitation: precipitation,
      );
      final setup = buildSetup(DateTime(2026, 6, 1)).copyWith(weather: weather(12.5, 2));
      await repository.addSetups([setup, buildSetup(DateTime(2026, 6, 2))]);
      await pumpEventQueue();
      expect(
        repository.weatherBounds,
        const WeatherBounds(minTemperature: 12.5, maxTemperature: 12.5, maxPrecipitation: 2),
      );

      final feedback = buildFeedback(DateTime(2026, 6, 3), setupId: setup.id).copyWith(weather: weather(-4, 18));
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();
      expect(
        repository.weatherBounds,
        const WeatherBounds(minTemperature: -4, maxTemperature: 12.5, maxPrecipitation: 18),
      );
    });

    group("activityNeedsFeedback", () {
      final geared = Bike(name: "Geared", person: null, stravaGear: "gear_1");

      StravaActivity ride(
        int id,
        DateTime start, {
        String? gearId = "gear_1",
        Duration elapsed = Duration.zero,
      }) => StravaActivity(
        id: id,
        name: "Ride $id",
        athlete: 1,
        sportType: SportType.Ride,
        startDate: start.toUtc(),
        startDateLocal: start,
        gearId: gearId,
        startLat: null,
        startLon: null,
        distance: null,
        totalElevationGain: null,
        movingTime: Duration.zero,
        elapsedTime: elapsed,
      );

      setUp(() async {
        await repository.addBikes([geared]);
        await repository.addSetups([
          buildSetup(DateTime(2026, 5, 1), bike: geared),
          buildSetup(DateTime(2026, 6, 1), bike: geared),
        ]);
        await pumpEventQueue();
      });

      test("is true for a ride since the current setup", () {
        expect(repository.activityNeedsFeedback(ride(1, DateTime(2026, 6, 2))), true);
        expect(repository.activityNeedsFeedback(ride(2, DateTime(2026, 6, 1))), true);
      });

      test("is false for a ride before the current setup", () {
        expect(repository.activityNeedsFeedback(ride(1, DateTime(2026, 5, 20))), false);
      });

      test("is true for a ride that ended on the current setup, though it started before it", () {
        final overlapping = ride(1, DateTime(2026, 5, 31, 23), elapsed: const Duration(hours: 3));

        expect(repository.activityNeedsFeedback(overlapping), true);
      });

      test("lists the feedbacks linked to a ride and those recorded on its bike during it", () async {
        final activity = ride(1, DateTime(2026, 6, 2, 10), elapsed: const Duration(hours: 2));
        final setupId = repository.resolveSetupId(bikeId: geared.id, atUtc: activity.startDate)!;
        RideFeedback at(DateTime local, {int? activityId, Bike? bike}) =>
            buildFeedback(local, setupId: setupId, bike: bike ?? geared).copyWith(stravaActivityId: activityId);
        final linked = at(DateTime(2026, 6, 9, 8), activityId: 1);
        final during = at(DateTime(2026, 6, 2, 11));
        final atEnd = at(DateTime(2026, 6, 2, 12));
        final before = at(DateTime(2026, 6, 2, 9, 59));
        final after = at(DateTime(2026, 6, 2, 12, 1));
        final otherRide = at(DateTime(2026, 6, 2, 11), activityId: 2);
        final otherBike = Bike(name: "Other", person: null, stravaGear: "gear_2");
        await repository.addBikes([otherBike]);
        final elsewhere = at(DateTime(2026, 6, 2, 11), bike: otherBike);
        await repository.addFeedbacks([linked, during, atEnd, before, after, otherRide, elsewhere]);
        await pumpEventQueue();

        expect(
          repository.feedbacksForActivity(activity).map((f) => f.id),
          unorderedEquals([linked.id, during.id, atEnd.id]),
        );
      });

      test("is false for a ride without a bike on its gear", () {
        expect(repository.activityNeedsFeedback(ride(1, DateTime(2026, 6, 2), gearId: "other")), false);
        expect(repository.activityNeedsFeedback(ride(2, DateTime(2026, 6, 2), gearId: null)), false);
      });

      test("is false for a bike without a setup yet", () async {
        await repository.addBikes([Bike(name: "No setup", person: null, stravaGear: "gear_2")]);
        await pumpEventQueue();

        expect(repository.activityNeedsFeedback(ride(1, DateTime(2026, 6, 2), gearId: "gear_2")), false);
      });

      test("is false once a feedback is linked, and true again after it is trashed", () async {
        final activity = ride(1, DateTime(2026, 6, 2));
        final setupId = repository.resolveSetupId(bikeId: geared.id, atUtc: activity.startDate)!;
        final feedback = buildFeedback(DateTime(2026, 6, 2, 18), setupId: setupId, bike: geared).copyWith(
          stravaActivityId: activity.id,
        );
        await repository.addFeedbacks([feedback]);
        await pumpEventQueue();

        expect(repository.activityNeedsFeedback(activity), false);
        expect(repository.activityNeedsFeedback(ride(2, DateTime(2026, 6, 3))), true);

        await repository.removeFeedbacks([feedback]);
        await pumpEventQueue();

        expect(repository.activityNeedsFeedback(activity), true);
      });
    });
  });

  group("AppRepository - Change propagation", () {
    late AppDatabase database;
    late AppRepository repository;
    final bike = Bike(name: "Geared", person: null, stravaGear: "gear_1");
    final pressure = NumericalAdjustment(name: "Pressure", notes: null, unit: null);
    final fork = Component(
      name: "Fork",
      componentType: ComponentType.fork,
      installations: [Installation.sinceBeginning(parent: bike.id)],
      adjustments: [pressure],
    );

    Setup buildSetup(DateTime datetime, {Map<String, AdjustmentValue> values = const {}}) => Setup(
      name: "Setup",
      tags: const {},
      datetime: datetime.toUtc(),
      datetimeLocal: datetime,
      bike: bike.id,
      person: null,
      bikeAdjustmentValues: values,
      personAdjustmentValues: const {},
    );

    late Setup reference;
    late Setup setup;

    setUp(() async {
      database = AppDatabase.memory();
      repository = AppRepository(database);
      await pumpEventQueue();
      await repository.addBikes([bike]);
      await repository.addComponents([fork]);
      reference = buildSetup(DateTime(2026, 5, 1), values: {pressure.id: const NumericalValue(80)});
      setup = buildSetup(DateTime(2026, 6, 1));
      await repository.addSetups([reference, setup]);
      await pumpEventQueue();
    });

    tearDown(() async {
      await repository.disposeAndAwaitCancellation();
      await database.close();
    });

    test("a feedback edit refreshes ranks and open issues without re-resolving setups", () async {
      final feedback = RideFeedback(
        bike: bike.id,
        setupId: setup.id,
        dateTimeUTC: DateTime(2026, 6, 2).toUtc(),
        dateTimeLocal: DateTime(2026, 6, 2),
        observations: {const FeedbackObservation.flag(IssueKey(FeedbackEnd.front, FeedbackAttribute.comfort))},
        comparisons: {FeedbackComparison(referenceSetupId: reference.id, aspect: const OverallAspect(), outcome: 2)},
      );
      await repository.addFeedbacks([feedback]);
      await pumpEventQueue();
      expect(repository.rankFor(setup.id)?.rank, 1);
      expect(repository.openIssuesFor(setup.id)?.issues.map((i) => i.aspect), [feedback.issues.single.aspect]);
      final history = repository.setupHistory;

      final edited = feedback.copyWith(
        observations: {const FeedbackObservation.flag(IssueKey(FeedbackEnd.rear, FeedbackAttribute.grip))},
        comparisons: {FeedbackComparison(referenceSetupId: reference.id, aspect: const OverallAspect(), outcome: -2)},
      );
      await repository.editFeedback(edited);
      await pumpEventQueue();

      expect(repository.rankFor(setup.id)?.rank, 2);
      expect(repository.rankFor(reference.id)?.rank, 1);
      expect(repository.openIssuesFor(setup.id)?.issues.map((i) => i.aspect), [edited.issues.single.aspect]);
      expect(repository.setupHistory, same(history));
    });

    test("a stats emission updates task status without re-resolving setups", () async {
      final rule = TaskRule(
        name: "Wash",
        tags: const {},
        association: BikeTaskAssociation(bike.id),
        interval: const DistanceThreshold(100000),
      );
      await repository.addTaskRules([rule]);
      await repository.addTaskEntries([
        TaskEntry(
          name: "Wash",
          dateTimeUTC: DateTime(2026, 6, 1).toUtc(),
          dateTimeLocal: DateTime(2026, 6, 1),
          taskRule: rule.id,
          association: BikeTaskAssociation(bike.id),
        ),
      ]);
      await pumpEventQueue();
      expect(repository.getTaskRuleStatus(rule).progress, 0);
      final history = repository.setupHistory;

      await repository.setStravaActivities([
        StravaActivity(
          id: 1,
          name: "Ride",
          athlete: 1,
          sportType: SportType.Ride,
          startDate: DateTime(2026, 6, 10).toUtc(),
          startDateLocal: DateTime(2026, 6, 10),
          gearId: "gear_1",
          startLat: null,
          startLon: null,
          distance: 50000,
          totalElevationGain: null,
          movingTime: Duration.zero,
          elapsedTime: Duration.zero,
        ),
      ]);
      await pumpEventQueue();

      expect(repository.getTaskRuleStatus(rule).progress, closeTo(0.5, 1e-9));
      expect(repository.setupHistory, same(history));
    });

    test("a component edit re-resolves setups", () async {
      expect(repository.setupHistory.previousBikeValuesOf(setup.id), {pressure.id: const NumericalValue(80)});

      final removedAt = DateTime(2026, 5, 15);
      await repository.editComponents([
        fork.copyWith(
          installations: [
            ...fork.installations,
            Uninstallation(dateTimeUTC: removedAt.toUtc(), dateTimeLocal: removedAt),
          ],
        ),
      ]);
      await pumpEventQueue();

      expect(repository.setupHistory.previousBikeValuesOf(setup.id), isEmpty);
    });
  });

  group("AppRepository - Initial load", () {
    late AppDatabase database;

    setUp(() {
      database = AppDatabase.memory();
    });

    tearDown(() async {
      await database.close();
    });

    test("a row that fails to decode fails initialDataLoaded instead of hanging", () async {
      final rule = TaskRule(name: "Chain Wax", tags: const {});
      await database.taskDao.insertRule(rule.toCompanion());
      await database.customStatement("UPDATE task_rules SET interval = 'not json' WHERE id = ?", [rule.id]);

      final repository = AppRepository(database);

      await expectLater(
        repository.initialDataLoaded.timeout(const Duration(seconds: 5)),
        throwsA(isA<FormatException>()),
      );
    });

    test("setups resolve once on start, whatever order the streams deliver in", () async {
      final bike = Bike(name: "Bike", person: null);
      final pressure = NumericalAdjustment(name: "Pressure", notes: null, unit: null);
      // A file reopened like at app start: while it opens, the streams can
      // deliver in another order than they subscribed in.
      final dir = await Directory.systemTemp.createTemp('resolve_once');
      final file = File('${dir.path}/db.sqlite');
      final seeded = AppDatabase.forTesting(AppDatabase.openFile(file));
      final seeding = AppRepository(seeded);
      await seeding.initialDataLoaded;
      await seeding.addBikes([bike]);
      await seeding.addComponents([
        Component(
          name: "Fork",
          componentType: ComponentType.fork,
          installations: [Installation.sinceBeginning(parent: bike.id)],
          adjustments: [pressure],
        ),
      ]);
      await seeding.addSetups([
        Setup(
          name: "Setup",
          tags: const {},
          datetime: DateTime.utc(2026, 5, 1),
          datetimeLocal: DateTime(2026, 5, 1),
          bike: bike.id,
          person: null,
          bikeAdjustmentValues: {pressure.id: const NumericalValue(80)},
          personAdjustmentValues: const {},
        ),
      ]);
      await seeding.disposeAndAwaitCancellation();
      await seeded.close();

      final reopened = AppDatabase.forTesting(AppDatabase.openFile(file));
      final repository = AppRepository(reopened);
      // Every resolve builds a new history.
      var resolves = 0;
      var history = repository.setupHistory;
      repository.addListener(() {
        if (identical(repository.setupHistory, history)) return;
        history = repository.setupHistory;
        resolves++;
      });
      await repository.initialDataLoaded;
      await pumpEventQueue();

      expect(resolves, 1);
      expect(repository.currentAdjustmentValues[pressure.id], const NumericalValue(80));
      await repository.disposeAndAwaitCancellation();
      await reopened.close();
      await dir.delete(recursive: true);
    });

    test("the stats queries start only after the initial data has loaded", () async {
      final statements = _StatementLog();
      final recorded = AppDatabase.forTesting(NativeDatabase.memory().interceptWith(statements));
      final repository = AppRepository(recorded);
      await repository.initialDataLoaded;
      expect(statements.selects.where((sql) => sql.contains('strava_activities')), isEmpty);

      await pumpEventQueue();
      expect(statements.selects.where((sql) => sql.contains('strava_activities')), isNotEmpty);
      await repository.disposeAndAwaitCancellation();
      await recorded.close();
    });
  });
}

class _StatementLog extends QueryInterceptor {
  final selects = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) async {
    selects.add(statement);
    // Slow, like a file database, so queued queries overlap.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return super.runSelect(executor, statement, args);
  }
}
