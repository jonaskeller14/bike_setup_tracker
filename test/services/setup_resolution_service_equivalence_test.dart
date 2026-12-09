import 'dart:math';

import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/person.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/models/setup_history.dart';
import 'package:bike_setup_tracker/services/component_hierarchy_resolver.dart';
import 'package:bike_setup_tracker/services/setup_resolution_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// The scan over every component per setup that `resolveSetups` replaced,
/// kept as the reference the indexed version must match.
({Map<String, Setup> setups, Map<String, AdjustmentValue> globalState, SetupHistory history}) _referenceResolve({
  required Map<String, Setup> setups,
  required Map<String, Bike> bikes,
  required Map<String, Person> persons,
  required Map<String, Component> components,
}) {
  final sortedSetupEntries = setups.entries.toList()..sort((a, b) => a.value.datetime.compareTo(b.value.datetime));
  final sortedSetups = Map.fromEntries(sortedSetupEntries);
  final hierarchy = ComponentHierarchyResolver(components);

  final currentSetupIds = <String>{};
  final remainingBikes = {
    for (final bike in bikes.values)
      if (!bike.isDeleted) bike.id,
  };
  for (final setup in sortedSetups.values.toList().reversed.where((s) => !s.isDeleted)) {
    if (remainingBikes.remove(setup.bike)) currentSetupIds.add(setup.id);
  }

  final globalState = <String, AdjustmentValue>{};
  final previousBikeValues = <String, Map<String, AdjustmentValue>>{};
  final previousPersonValues = <String, Map<String, AdjustmentValue>>{};
  for (final setup in sortedSetups.values) {
    final bikeAdjustmentIds = <String>{};
    if (bikes[setup.bike] != null) {
      for (final component in components.values) {
        if (hierarchy.bikeAt(component.id, setup.datetime) == setup.bike) {
          bikeAdjustmentIds.addAll(component.adjustments.map((adjustment) => adjustment.id));
        }
      }
    }
    final personAdjustmentIds = {...?persons[setup.person]?.adjustments.map((adjustment) => adjustment.id)};
    previousBikeValues[setup.id] = {
      for (final id in bikeAdjustmentIds)
        if (globalState.containsKey(id)) id: globalState[id]!,
    };
    previousPersonValues[setup.id] = {
      for (final id in personAdjustmentIds)
        if (globalState.containsKey(id)) id: globalState[id]!,
    };
    globalState
      ..addAll(setup.bikeAdjustmentValues)
      ..addAll(setup.personAdjustmentValues);
  }

  return (
    setups: sortedSetups,
    globalState: globalState,
    history: SetupHistory(
      currentSetupIds: currentSetupIds,
      previousBikeValues: previousBikeValues,
      previousPersonValues: previousPersonValues,
    ),
  );
}

final _epoch = DateTime.utc(2025, 1, 1);
DateTime _at(int minutes) => _epoch.add(Duration(minutes: minutes));

Installation _bike(String bikeId, int minutes) =>
    BikeInstallation(bikeId: bikeId, dateTimeUTC: _at(minutes), dateTimeLocal: _at(minutes).toLocal());
Installation _component(String parentId, int minutes) => ComponentInstallation(
  parentComponentId: parentId,
  dateTimeUTC: _at(minutes),
  dateTimeLocal: _at(minutes).toLocal(),
);
Installation _uninstall(int minutes) =>
    Uninstallation(dateTimeUTC: _at(minutes), dateTimeLocal: _at(minutes).toLocal());
Installation _archive(int minutes) => Archival(dateTimeUTC: _at(minutes), dateTimeLocal: _at(minutes).toLocal());

Component _part(String id, List<Installation> installations, {int adjustments = 1}) => Component(
  id: id,
  name: id,
  componentType: ComponentType.other,
  installations: installations,
  adjustments: [
    for (var i = 0; i < adjustments; i++) TextAdjustment(id: '$id-adj$i', name: '$id $i', notes: null, unit: null),
  ],
);

Setup _setup(
  String id,
  DateTime datetime,
  String bikeId,
  Map<String, AdjustmentValue> bikeValues, {
  bool isDeleted = false,
}) => Setup(
  id: id,
  isDeleted: isDeleted,
  datetime: datetime,
  datetimeLocal: datetime.toLocal(),
  bike: bikeId,
  person: 'rider',
  tags: const {},
  bikeAdjustmentValues: bikeValues,
  personAdjustmentValues: {'rider-adj': TextValue.orNull(id)!},
);

void _expectEquivalent({
  required Map<String, Setup> setups,
  required Map<String, Bike> bikes,
  required Map<String, Person> persons,
  required Map<String, Component> components,
}) {
  final actual = SetupResolutionService.resolveSetups(
    setups: setups,
    bikes: bikes,
    persons: persons,
    components: components,
  );
  final expected = _referenceResolve(setups: setups, bikes: bikes, persons: persons, components: components);

  expect(actual.setups.keys.toList(), expected.setups.keys.toList());
  expect(actual.globalState, expected.globalState);
  expect(actual.history.currentSetupIds, expected.history.currentSetupIds);
  expect(actual.history.previousPersonValues, expected.history.previousPersonValues);
  for (final setupId in expected.setups.keys) {
    final expectedValues = expected.history.previousBikeValues[setupId]!;
    final actualValues = actual.history.previousBikeValues[setupId];
    expect(actualValues, expectedValues, reason: 'previousBikeValues of $setupId');
    expect(actualValues!.keys.toList(), expectedValues.keys.toList(), reason: 'adjustment order of $setupId');
  }
}

void main() {
  final rider = Person(
    id: 'rider',
    name: 'Rider',
    adjustments: [TextAdjustment(id: 'rider-adj', name: 'Weight', notes: null, unit: null)],
  );
  final persons = {rider.id: rider};

  group('SetupResolutionService.resolveSetups matches the per-component scan', () {
    test('on nested chains, wheel swaps, archival, deleted parents and deleted bikes', () {
      final components = {
        for (final component in [
          _part('fork', [_bike('a', 0), _uninstall(30), _bike('b', 50), _archive(80)], adjustments: 2),
          _part('damper', [_component('fork', 0), _component('fork2', 40)]),
          _part('fork2', [_bike('b', 20)]),
          _part('wheel', [_bike('a', 0), _bike('b', 20), _uninstall(40), _bike('a', 60)], adjustments: 0),
          _part('tire', [_component('wheel', 10)]),
          _part('insert', [_component('tire', 10), _uninstall(70)]),
          _part('orphan', [_bike('a', 0), _component('trashed-parent', 25)]),
          _part('x', [_bike('a', 0), _component('y', 70)]),
          _part('y', [_bike('b', 0), _component('x', 70)]),
          _part('trashed-bike-part', [_bike('c', 0)]),
          _part('never-installed', const []),
        ])
          component.id: component,
      };
      final bikes = {
        'a': Bike(id: 'a', name: 'A', person: 'rider'),
        'b': Bike(id: 'b', name: 'B', person: 'rider'),
        'c': Bike(id: 'c', name: 'C', person: 'rider', isDeleted: true),
      };
      final adjustmentIds = [
        for (final c in components.values)
          for (final a in c.adjustments) a.id,
      ];

      var index = 0;
      final setups = <String, Setup>{};
      for (final minutes in [0, 10, 20, 25, 30, 40, 50, 60, 70, 80, 90]) {
        for (final offset in const [Duration(minutes: -1), Duration.zero, Duration(seconds: 30)]) {
          for (final bikeId in const ['a', 'b', 'c', 'missing']) {
            final id = 's${index++}';
            setups[id] = _setup(id, _at(minutes).add(offset), bikeId, {
              for (final (i, adjustmentId) in adjustmentIds.indexed)
                if ((i + index) % 3 == 0) adjustmentId: TextValue.orNull('$id-$i')!,
            }, isDeleted: index % 17 == 0);
          }
        }
      }

      _expectEquivalent(setups: setups, bikes: bikes, persons: persons, components: components);
    });

    test('on randomized hierarchies', () {
      const bikeIds = ['a', 'b', 'c', 'missing'];
      for (var seed = 0; seed < 50; seed++) {
        final rng = Random(seed);
        final componentIds = [for (var i = 0; i < 14; i++) 'c$i'];
        final components = <String, Component>{};
        for (final id in componentIds) {
          final times = {for (var i = rng.nextInt(5); i > 0; i--) rng.nextInt(12) * 10}.toList()..sort();
          components[id] = _part(id, [
            for (final minutes in times)
              switch (rng.nextInt(6)) {
                0 || 1 => _bike(bikeIds[rng.nextInt(bikeIds.length)], minutes),
                2 ||
                3 => _component(rng.nextInt(8) == 0 ? 'gone' : componentIds[rng.nextInt(componentIds.length)], minutes),
                4 => _uninstall(minutes),
                _ => _archive(minutes),
              },
          ], adjustments: rng.nextInt(3));
        }
        final bikes = {
          for (final id in bikeIds.take(3)) id: Bike(id: id, name: id, person: 'rider', isDeleted: rng.nextInt(4) == 0),
        };
        final adjustmentIds = [
          for (final c in components.values)
            for (final a in c.adjustments) a.id,
        ];
        final setups = {
          for (var i = 0; i < 40; i++)
            's$i': _setup(
              's$i',
              _at(rng.nextInt(13) * 10).add(Duration(seconds: [0, 0, 30, -30][rng.nextInt(4)])),
              bikeIds[rng.nextInt(bikeIds.length)],
              {
                for (final adjustmentId in adjustmentIds)
                  if (rng.nextBool()) adjustmentId: TextValue.orNull('s$i')!,
              },
              isDeleted: rng.nextInt(10) == 0,
            ),
        };

        _expectEquivalent(setups: setups, bikes: bikes, persons: persons, components: components);
      }
    });
  });
}
