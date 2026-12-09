import 'dart:async';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/database/daos/components_dao.dart';
import 'package:bike_setup_tracker/database/daos/setups_dao.dart';
import 'package:bike_setup_tracker/database/daos/watch_reads.dart';
import 'package:bike_setup_tracker/database/mappers.dart';
import 'package:bike_setup_tracker/models/adjustment/adjustment.dart';
import 'package:bike_setup_tracker/models/bike.dart';
import 'package:bike_setup_tracker/models/component/component.dart';
import 'package:bike_setup_tracker/models/component/installation.dart';
import 'package:bike_setup_tracker/models/person.dart';
import 'package:bike_setup_tracker/models/selected_data.dart';
import 'package:bike_setup_tracker/models/setup.dart';
import 'package:bike_setup_tracker/services/database_migration_service.dart';
import 'package:drift/drift.dart' hide Component;
import 'package:flutter_test/flutter_test.dart';

/// The single joins the grouped reads replaced, kept as the reference.
Future<List<ComponentWithData>> _referenceComponents(AppDatabase db, {required bool includeDeleted}) async {
  final componentQuery = db.select(db.components)..orderBy([(t) => OrderingTerm(expression: t.orderIndex)]);
  if (!includeDeleted) componentQuery.where((t) => t.isDeleted.equals(false));
  final rows = await componentQuery.join([
    leftOuterJoin(db.adjustments, db.adjustments.componentId.equalsExp(db.components.id)),
    leftOuterJoin(db.installations, db.installations.componentId.equalsExp(db.components.id)),
  ]).get();
  final grouped = <String, ComponentWithData>{};
  for (final row in rows) {
    final component = row.readTable(db.components);
    final adjustment = row.readTableOrNull(db.adjustments);
    final installation = row.readTableOrNull(db.installations);
    final entry = grouped.putIfAbsent(
      component.id,
      () => ComponentWithData(component: component, adjustments: [], installations: []),
    );
    if (adjustment != null && !entry.adjustments.any((a) => a.id == adjustment.id)) entry.adjustments.add(adjustment);
    if (installation != null && !entry.installations.any((i) => i.id == installation.id)) {
      entry.installations.add(installation);
    }
  }
  for (final entry in grouped.values) {
    entry.adjustments.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    entry.installations.sort((a, b) => a.dateTimeUTC.compareTo(b.dateTimeUTC));
  }
  return grouped.values.toList();
}

Future<List<SetupWithValues>> _referenceSetups(AppDatabase db, {required bool includeDeleted}) async {
  final setupQuery = db.select(db.setups);
  if (!includeDeleted) setupQuery.where((t) => t.isDeleted.equals(false));
  final rows = await setupQuery.join([
    leftOuterJoin(db.setupAdjustmentValues, db.setupAdjustmentValues.setupId.equalsExp(db.setups.id)),
    leftOuterJoin(db.adjustments, db.adjustments.id.equalsExp(db.setupAdjustmentValues.adjustmentId)),
  ]).get();
  final grouped = <String, SetupWithValues>{};
  for (final row in rows) {
    final setup = row.readTable(db.setups);
    final value = row.readTableOrNull(db.setupAdjustmentValues);
    final entry = grouped.putIfAbsent(setup.id, () => SetupWithValues(setup: setup, values: []));
    if (value != null) entry.values.add(TypedSetupValue(value: value, adjustment: row.readTableOrNull(db.adjustments)));
  }
  return grouped.values.toList();
}

// Rows as text: drift's `==` compares list columns (attachments, tags) by identity.
Map<String, Object?> _component(ComponentWithData c) => {
  'component': '${c.component}',
  'adjustments': [for (final a in c.adjustments) '$a'],
  'installations': [for (final i in c.installations) '$i'],
};

Map<String, Object?> _setup(SetupWithValues s) => {
  'setup': '${s.setup}',
  'values': [for (final v in s.values) '${v.value} ${v.adjustment}'],
};

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.memory();
  });

  tearDown(() async {
    await database.close();
  });

  final t0 = DateTime.utc(2025, 3, 1);
  DateTime at(int days) => t0.add(Duration(days: days));

  NumericalAdjustment numerical(String id) =>
      NumericalAdjustment(id: id, name: id, notes: null, unit: AdjustmentUnit.fromLegacy('psi'), min: 0, max: 100);

  Installation onBike(String id, int days) =>
      BikeInstallation(id: id, bikeId: 'bike', dateTimeUTC: at(days), dateTimeLocal: at(days).copyWith(isUtc: false));
  Installation off(String id, int days) =>
      Uninstallation(id: id, dateTimeUTC: at(days), dateTimeLocal: at(days).copyWith(isUtc: false));

  Setup setup(String id, int days, Map<String, AdjustmentValue> bikeValues, {bool isDeleted = false}) => Setup(
    id: id,
    isDeleted: isDeleted,
    datetime: at(days),
    datetimeLocal: at(days).copyWith(isUtc: false),
    tags: const {'tag'},
    bike: 'bike',
    person: 'rider',
    bikeAdjustmentValues: bikeValues,
    personAdjustmentValues: const {'weight': NumericalValue(72)},
  );

  /// A fork reinstalled several times with several adjustments (the cross
  /// product of the join), parts without adjustments or installations, a
  /// trashed component, person adjustments, setups without values, a
  /// trashed setup and a value whose adjustment is gone.
  Future<void> insertFixture() async {
    await DatabaseMigrationService(database).migrateFromSelectedData(
      SelectedData(
        bikes: {'bike': Bike(id: 'bike', name: 'Bike', person: 'rider')},
        persons: {
          'rider': Person(
            id: 'rider',
            name: 'Rider',
            adjustments: [numerical('weight'), numerical('height')],
          ),
        },
        components: {
          'fork': Component(
            id: 'fork',
            name: 'Fork',
            componentType: ComponentType.fork,
            orderIndex: 2,
            adjustments: [numerical('air'), numerical('rebound'), numerical('hsc'), numerical('lsc')],
            installations: [
              onBike('i1', 0),
              off('i2', 90),
              onBike('i3', 97),
              off('i4', 200),
              onBike('i5', 207),
            ],
          ),
          'tire': Component(
            id: 'tire',
            name: 'Tire',
            componentType: ComponentType.tire,
            orderIndex: 0,
            adjustments: [numerical('pressure')],
            installations: const [],
          ),
          'stem': Component(
            id: 'stem',
            name: 'Stem',
            componentType: ComponentType.stem,
            orderIndex: 1,
            adjustments: const [],
            installations: [onBike('i6', 0)],
          ),
          'trashed': Component(
            id: 'trashed',
            name: 'Trashed',
            isDeleted: true,
            componentType: ComponentType.shock,
            orderIndex: 3,
            adjustments: [numerical('trashedAir')],
            installations: [onBike('i7', 0), off('i8', 10)],
          ),
        },
        setups: {
          's1': setup('s1', 5, {'air': const NumericalValue(60), 'rebound': const NumericalValue(8)}),
          's2': setup('s2', 100, const {}),
          's3': setup('s3', 120, {'lsc': const NumericalValue(3), 'air': const NumericalValue(62)}),
          'deleted': setup('deleted', 130, {'hsc': const NumericalValue(2)}, isDeleted: true),
          'dangling': setup('dangling', 140, {'pressure': const NumericalValue(1.8)}),
        },
      ),
    );
    await database
        .into(database.setupAdjustmentValues)
        .insert(SetupAdjustmentValuesCompanion.insert(setupId: 'dangling', adjustmentId: 'gone', value: '4'));
  }

  group('ComponentsDao grouped reads', () {
    setUp(insertFixture);

    test('watchAllComponentsWithData equals the join, in order', () async {
      final grouped = await database.componentsDao.watchAllComponentsWithData().first;

      expect(
        grouped.map(_component).toList(),
        (await _referenceComponents(database, includeDeleted: false)).map(_component).toList(),
      );
      expect(grouped.map((c) => c.component.id), ['tire', 'stem', 'fork']);
      expect(grouped.last.installations.map((i) => i.id), ['i1', 'i2', 'i3', 'i4', 'i5']);
    });

    test('getAllComponentsWithDataBypass equals the join, trashed included', () async {
      final grouped = await database.componentsDao.getAllComponentsWithDataBypass();

      expect(
        grouped.map(_component).toList(),
        unorderedEquals((await _referenceComponents(database, includeDeleted: true)).map(_component)),
      );
      expect(grouped.map((c) => c.component.id), contains('trashed'));
    });
  });

  group('SetupsDao grouped reads', () {
    setUp(insertFixture);

    test('watchAllSetupsWithValues equals the join', () async {
      final grouped = await database.setupsDao.watchAllSetupsWithValues().first;

      expect(
        grouped.map(_setup).toList(),
        unorderedEquals((await _referenceSetups(database, includeDeleted: false)).map(_setup)),
      );
      final dangling = grouped
          .singleWhere((s) => s.setup.id == 'dangling')
          .setup
          .toModel(
            values: grouped.singleWhere((s) => s.setup.id == 'dangling').values,
          );
      expect(dangling.bikeAdjustmentValues['gone'], isA<UnresolvedValue>());
    });

    test('getAllSetupsWithValuesBypass equals the join, trashed included', () async {
      final grouped = await database.setupsDao.getAllSetupsWithValuesBypass();

      expect(
        grouped.map(_setup).toList(),
        unorderedEquals((await _referenceSetups(database, includeDeleted: true)).map(_setup)),
      );
      expect(grouped.map((s) => s.setup.id), contains('deleted'));
    });

    test('a value written later is read back with its adjustment', () async {
      final emissions = <List<SetupWithValues>>[];
      final subscription = database.setupsDao.watchAllSetupsWithValues().listen(emissions.add);
      await pumpEventQueue();

      await database.setupsDao.upsertSetupValue(
        SetupAdjustmentValuesCompanion.insert(setupId: 's2', adjustmentId: 'hsc', value: '5'),
      );
      await pumpEventQueue();
      await subscription.cancel();

      final s2 = emissions.last.singleWhere((s) => s.setup.id == 's2');
      expect(s2.values.map((v) => (v.value.adjustmentId, v.adjustment?.id)), [('hsc', 'hsc'), ('weight', 'weight')]);
    });
  });

  group('watchReads', () {
    test('emits on listen and after a write to any watched table, not to others', () async {
      var reads = 0;
      final emissions = <int>[];
      final subscription = database
          .watchReads([database.setups, database.setupAdjustmentValues], () async => ++reads)
          .listen(emissions.add);
      await pumpEventQueue();
      expect(emissions, [1]);

      await database.into(database.bikes).insert(Bike(id: 'bike', name: 'Bike', person: null).toCompanion());
      await pumpEventQueue();
      expect(emissions, [1], reason: 'bikes are not watched');

      await database.setupsDao.insertSetup(setup('s1', 0, const {}).toCompanion());
      await pumpEventQueue();
      await database.setupsDao.upsertSetupValue(
        SetupAdjustmentValuesCompanion.insert(setupId: 's1', adjustmentId: 'air', value: '60'),
      );
      await pumpEventQueue();
      expect(emissions, [1, 2, 3]);

      await subscription.cancel();
    });

    test('a write supersedes a read still running: its result is dropped', () async {
      final firstRead = Completer<void>();
      var reads = 0;
      final emissions = <int>[];
      final subscription = database
          .watchReads([database.bikes], () async {
            if (++reads == 1) {
              await firstRead.future;
              return -1;
            }
            return (await database.select(database.bikes).get()).length;
          })
          .listen(emissions.add);
      await pumpEventQueue();

      await database.into(database.bikes).insert(Bike(id: 'a', name: 'a', person: null).toCompanion());
      await pumpEventQueue();
      firstRead.complete();
      await pumpEventQueue();

      expect(emissions, [1]);

      await subscription.cancel();
    });

    test('a failing read is reported and the next write reads again', () async {
      var fail = true;
      final errors = <Object>[];
      final emissions = <int>[];
      final subscription = database
          .watchReads([database.bikes], () async {
            if (fail) throw StateError('read failed');
            return (await database.select(database.bikes).get()).length;
          })
          .listen(emissions.add, onError: errors.add);
      await pumpEventQueue();
      expect(errors, hasLength(1));

      fail = false;
      await database.into(database.bikes).insert(Bike(id: 'bike', name: 'Bike', person: null).toCompanion());
      await pumpEventQueue();
      expect(emissions, [1]);

      await subscription.cancel();
    });
  });
}
