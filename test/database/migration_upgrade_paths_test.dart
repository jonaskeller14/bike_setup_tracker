import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/database/tables/sync_outbox.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// End-to-end migration coverage for every supported upgrade entry point.
///
/// Single-step upgrades (vN-1 -> vN) are *not* enough: each `TableMigration`
/// step recreates its table from the **current** Dart schema, so a column added
/// in a later version silently changes the SQL that an earlier step emits. That
/// only blows up on long upgrade paths — e.g. the v8 `images` column broke the
/// `from < 4` setups recreation for anyone crossing the v4 boundary, while
/// v7 -> v8 users were unaffected.
///
/// Each case seeds a real database file at an older schema version, then
/// re-opens it through [AppDatabase.forTesting] so drift runs the *actual*
/// open-time upgrade machinery to the current schema.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bst_migration_test');
  });

  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  // Reshapes a freshly-created (current-schema) database back to [version] by
  // undoing every structural change introduced after it, newest-first. This lets
  // us drive the real `onUpgrade` from any historical version without
  // hand-writing each full schema. v4 (setups.name NOT NULL -> nullable)
  // and the data-only steps (v2, v11, v12) need no
  // structural undo — their steps rewrite/recreate the affected tables
  // regardless of the starting column shape.
  Future<void> reshapeToVersion(AppDatabase db, int version) async {
    if (version >= 26 && version < 30) {
      // v30 dropped the feedback observations, the comparison aspect and the
      // session goal; the v26 tables had them.
      await db.customStatement(_v29FeedbackObservations);
      await db.customStatement('DROP TABLE feedback_comparisons');
      await db.customStatement(_v29FeedbackComparisons);
      await db.customStatement("ALTER TABLE test_sessions ADD COLUMN goal TEXT NOT NULL DEFAULT '[]'");
    }
    if (version < 29) {
      // v29 added the setups set-now marks.
      await db.customStatement('ALTER TABLE setups DROP COLUMN set_now_adjustment_ids');
    }
    if (version < 28) {
      // v28 added the sync outbox, its triggers and the sync state tables.
      for (final trigger in syncOutboxTriggers) {
        await db.customStatement('DROP TRIGGER ${trigger.entityName}');
      }
      for (final table in _syncTables) {
        await db.customStatement('DROP TABLE $table');
      }
    }
    if (version < 27) {
      // v27 added where a setup was copied from.
      await db.customStatement('ALTER TABLE setups DROP COLUMN source_setup_id');
      await db.customStatement('ALTER TABLE setups DROP COLUMN source_kind');
    }
    if (version < 26) {
      // v26 added the feedback tables and setups.test_session_id.
      for (final table in _feedbackTables) {
        await db.customStatement('DROP TABLE $table');
      }
      await db.customStatement('ALTER TABLE setups DROP COLUMN test_session_id');
    }
    if (version >= 5 && version < 25) {
      // v25 dropped the rating v2 tables, which exist from v5 on.
      for (final table in _ratingV2Tables) {
        await db.customStatement('CREATE TABLE $table (id TEXT NOT NULL PRIMARY KEY)');
      }
    }
    if (version < 24) {
      // v24 added the strava_activities gear/date index.
      await db.customStatement('DROP INDEX strava_activities_gear_date_idx');
    }
    if (version < 22) {
      // v22 replaced the components preset key pair with the preset map.
      await db.customStatement('ALTER TABLE components DROP COLUMN preset');
      for (final column in _componentPresetKeyColumns) {
        await db.customStatement('ALTER TABLE components ADD COLUMN $column TEXT');
      }
    }
    if (version < 21) {
      // v21 added attachments to task_rules and task_entries.
      await db.customStatement('ALTER TABLE task_rules DROP COLUMN attachments');
      await db.customStatement('ALTER TABLE task_entries DROP COLUMN attachments');
    }
    if (version < 20) {
      // v20 replaced setups.images with attachments and added attachments to
      // bikes and components.
      await db.customStatement('ALTER TABLE setups RENAME COLUMN attachments TO images');
      await db.customStatement('ALTER TABLE bikes DROP COLUMN attachments');
      await db.customStatement('ALTER TABLE components DROP COLUMN attachments');
    }
    if (version < 19) {
      // v19 added the components preset key pair.
      for (final column in _componentPresetKeyColumns) {
        await db.customStatement('ALTER TABLE components DROP COLUMN $column');
      }
    }
    if (version < 18) {
      // v18 added the bikes.initial_* stats columns.
      for (final column in _bikeInitialStatsColumns) {
        await db.customStatement('ALTER TABLE bikes DROP COLUMN $column');
      }
    }
    if (version < 17) {
      // v17 added the installation hierarchy lookup indexes.
      await db.customStatement('DROP INDEX installations_component_date_idx');
      await db.customStatement('DROP INDEX installations_parent_lookup_idx');
    }
    if (version < 13) {
      // v13 added setups.is_bookmarked.
      await db.customStatement('ALTER TABLE setups DROP COLUMN is_bookmarked');
    }
    if (version < 10) {
      // v10 added strava_activities.workout_type.
      await db.customStatement('ALTER TABLE strava_activities DROP COLUMN workout_type');
    }
    if (version < 9) {
      // v9 added installations.parent_type.
      await db.customStatement('ALTER TABLE installations DROP COLUMN parent_type');
    }
    if (version < 8) {
      // v8 added setups.images.
      await db.customStatement('ALTER TABLE setups DROP COLUMN images');
    }
    if (version < 7) {
      // v7 dropped the `category` column from adjustments.
      await db.customStatement('ALTER TABLE adjustments ADD COLUMN category TEXT');
    }
    if (version < 5) {
      // v5 dropped adjustments.rating_id.
      await db.customStatement('ALTER TABLE adjustments ADD COLUMN rating_id TEXT');
    }
    if (version < 3) {
      // v3 added task_rules.tags.
      await db.customStatement('ALTER TABLE task_rules DROP COLUMN tags');
    }
  }

  // Seeds a single setup row via raw SQL — the typed API can't be used here
  // because the reshaped schema predates the `attachments` and `is_bookmarked`
  // columns. `name` is the legacy placeholder the v4 step is expected to clear.
  Future<void> seedSetup(AppDatabase db) async {
    const epochSeconds = 1700000000; // 2023-11-14, arbitrary but valid.
    await db.customStatement(
      'INSERT INTO setups '
      '(id, bike_id, name, is_deleted, last_modified, datetime, datetime_local, tags) '
      "VALUES ('s1', 'b1', 'Unnamed Setup', 0, $epochSeconds, $epochSeconds, $epochSeconds, '[]')",
    );
  }

  // Seeds a single installation row (on a bike) via raw SQL. The reshaped
  // schema for versions < 9 lacks `parent_type`, so we omit it here; the v9
  // migration step is expected to add the column with the correct default.
  Future<void> seedInstallation(AppDatabase db) async {
    const epochSeconds = 1700000000;
    await db.customStatement(
      'INSERT INTO installations '
      '(id, component_id, parent, date_time_u_t_c, date_time_local) '
      "VALUES ('i1', 'c1', 'b1', $epochSeconds, $epochSeconds)",
    );
  }

  // Seeds the component the installation above points at, without any preset
  // column, so the upgrade has a pre-existing row to widen.
  Future<void> seedComponent(AppDatabase db) async {
    const epochSeconds = 1700000000;
    await db.customStatement(
      'INSERT INTO components (id, last_modified, name, component_type) '
      "VALUES ('c1', $epochSeconds, 'Fork', 'fork')",
    );
  }

  // Seeds a single bike row via raw SQL, without the v18 initial stats columns.
  Future<void> seedBike(AppDatabase db) async {
    const epochSeconds = 1700000000;
    await db.customStatement(
      'INSERT INTO bikes (id, last_modified, name) '
      "VALUES ('b1', $epochSeconds, 'Bike')",
    );
  }

  // Seeds a task rule and one entry of it via raw SQL, without the v3 `tags`
  // and v21 `attachments` columns.
  Future<void> seedTask(AppDatabase db) async {
    const epochSeconds = 1700000000;
    await db.customStatement(
      'INSERT INTO task_rules (id, last_modified, name) '
      "VALUES ('tr1', $epochSeconds, 'Service fork')",
    );
    await db.customStatement(
      'INSERT INTO task_entries (id, last_modified, name, date_time_u_t_c, date_time_local, task_rule) '
      "VALUES ('te1', $epochSeconds, 'Fork serviced', $epochSeconds, $epochSeconds, 'tr1')",
    );
  }

  // Builds a db file seeded at [startVersion]. [extraStatements] run against the
  // seeded schema right before the version is stamped.
  Future<File> seedFileAt(int startVersion, {List<String> extraStatements = const []}) async {
    final file = File(p.join(tempDir.path, 'v$startVersion.sqlite'));

    final seed = AppDatabase.forTesting(NativeDatabase(file));
    // Force the lazy open so onCreate (createAll @ v8) runs before we reshape.
    await seed.customSelect('SELECT 1').get();
    // FKs off so we can drop/re-add columns and seed an orphan setup row.
    await seed.customStatement('PRAGMA foreign_keys = OFF');
    await reshapeToVersion(seed, startVersion);
    await seedSetup(seed);
    await seedInstallation(seed);
    await seedComponent(seed);
    await seedBike(seed);
    await seedTask(seed);
    // From v28 on the outbox triggers exist and catch the seed rows; drop
    // those so the outbox check below only sees what the upgrade enqueued.
    if (startVersion >= 28) await seed.customStatement('DELETE FROM sync_outbox');
    for (final statement in extraStatements) {
      await seed.customStatement(statement);
    }
    await seed.customStatement('PRAGMA user_version = $startVersion');
    await seed.close();
    return file;
  }

  // Builds a db file seeded at [startVersion] and re-opens it so drift runs the
  // real upgrade to the current schema. Returns the upgraded database.
  Future<AppDatabase> migrateFrom(int startVersion) async {
    final file = await seedFileAt(startVersion);

    // Re-open: drift sees user_version < schemaVersion and runs onUpgrade.
    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    await upgraded.customSelect('SELECT 1').get(); // triggers open + migration
    return upgraded;
  }

  Future<Set<String>> columnNames(AppDatabase db, String table) async {
    final rows = await db.customSelect('PRAGMA table_info($table)').get();
    return rows.map((r) => r.read<String>('name')).toSet();
  }

  Future<int> columnCount(AppDatabase db, String table, String column) async {
    final rows = await db.customSelect('PRAGMA table_info($table)').get();
    return rows.where((r) => r.read<String>('name') == column).length;
  }

  group('onUpgrade from every prior version to the current schema', () {
    // Covers the full range of jump sizes: the v12 case is a single step, the
    // v1 case crosses every TableMigration in the strategy.
    for (final startVersion in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29]) {
      test('v$startVersion -> current completes and preserves seed rows', () async {
        final db = await migrateFrom(startVersion);
        addTearDown(db.close);

        // Every path ends with exactly the v20 `attachments` column on setups —
        // whether added by the v4 recreation, the v8 step or the v20 step —
        // and without the unshipped `images` column.
        expect(
          await columnNames(db, 'setups'),
          contains('attachments'),
          reason: 'attachments column missing after v$startVersion upgrade',
        );
        expect(
          await columnNames(db, 'setups'),
          isNot(contains('images')),
          reason: 'images column left behind after v$startVersion upgrade',
        );

        // The installations table ends up with the v9 `parent_type` column.
        expect(
          await columnNames(db, 'installations'),
          contains('parent_type'),
          reason: 'parent_type column missing after v$startVersion upgrade',
        );

        // The strava_activities table ends up with the v10 `workout_type` column.
        expect(
          await columnNames(db, 'strava_activities'),
          contains('workout_type'),
          reason: 'workout_type column missing after v$startVersion upgrade',
        );

        // The setups table ends up with the v13 `is_bookmarked` column —
        // whether it was added by the v13 step or by the v4 recreation.
        expect(
          await columnNames(db, 'setups'),
          contains('is_bookmarked'),
          reason: 'is_bookmarked column missing after v$startVersion upgrade',
        );

        final stravaIndexes = await db.customSelect("PRAGMA index_list('strava_activities')").get();
        expect(
          stravaIndexes.map((r) => r.read<String>('name')),
          contains('strava_activities_gear_date_idx'),
          reason: 'gear/date index missing after v$startVersion upgrade',
        );

        // The seeded installation row (parent='b1') got the 'bike' default.
        final instRows = await db.customSelect(
          "SELECT parent_type FROM installations WHERE id = 'i1'",
        ).get();
        expect(instRows, hasLength(1));
        expect(instRows.single.read<String>('parent_type'), 'bike');

        // The seeded row survived the migration.
        final rows = await db.customSelect('SELECT id, name, attachments, is_bookmarked FROM setups').get();
        expect(rows, hasLength(1));
        final row = rows.single;
        expect(row.read<String>('id'), 's1');

        // attachments defaulted to the empty list, and the converter round-trips it.
        expect(row.read<String>('attachments'), '[]');
        final typed = await (db.select(db.setups)..where((t) => t.id.equals('s1'))).getSingle();
        expect(typed.attachments, isEmpty);

        // Setups recorded before bookmarks existed come back unbookmarked.
        expect(typed.isBookmarked, isFalse);

        // The v4 step clears the legacy 'Unnamed Setup' placeholder, but only on
        // upgrades that start before v4.
        if (startVersion < 4) {
          expect(row.read<String?>('name'), isNull,
              reason: 'v4 step should clear the legacy placeholder name');
        } else {
          expect(row.read<String?>('name'), 'Unnamed Setup');
        }

        // Schema converged on the post-v7 column drops and the v25 rating
        // table drops regardless of entry point.
        expect(await columnNames(db, 'adjustments'), isNot(contains('category')));
        expect(await columnNames(db, 'adjustments'), isNot(contains('rating_id')));
        for (final table in _ratingV2Tables) {
          expect(await columnNames(db, table), isEmpty, reason: '$table left behind after v$startVersion upgrade');
        }
        expect(await columnNames(db, 'task_rules'), contains('tags'));

        // The v18 step adds the bike initial stats, defaulting to zero.
        expect(await columnNames(db, 'bikes'), containsAll(_bikeInitialStatsColumns));
        final bike = await (db.select(db.bikes)..where((t) => t.id.equals('b1'))).getSingle();
        expect(bike.initialDistance, 0.0);
        expect(bike.initialMovingTime, Duration.zero);
        expect(bike.initialActivityCount, 0);

        // Every path ends with exactly the v22 `preset` column, whether the v22
        // step recreated the table or added it, and without the v19 key pair.
        expect(await columnCount(db, 'components', 'preset'), 1);
        expect(await columnNames(db, 'components'), isNot(contains(anyOf(_componentPresetKeyColumns))));
        final component = await (db.select(db.components)..where((t) => t.id.equals('c1'))).getSingle();
        expect(component.name, 'Fork');
        expect(component.preset, isNull);

        // The v20 step adds attachments to bikes and components.
        expect(await columnNames(db, 'bikes'), contains('attachments'));
        expect(await columnNames(db, 'components'), contains('attachments'));
        expect(bike.attachments, isEmpty);
        expect(component.attachments, isEmpty);

        // The v21 step adds attachments to task rules and task entries.
        expect(await columnCount(db, 'task_rules', 'attachments'), 1);
        expect(await columnCount(db, 'task_entries', 'attachments'), 1);
        final taskRule = await (db.select(db.taskRules)..where((t) => t.id.equals('tr1'))).getSingle();
        final taskEntry = await (db.select(db.taskEntries)..where((t) => t.id.equals('te1'))).getSingle();
        expect(taskRule.attachments, isEmpty);
        expect(taskEntry.attachments, isEmpty);

        // Every path ends with exactly one v26 `test_session_id` column on
        // setups, whether the v4/v20 recreation or the v26 step added it.
        expect(await columnCount(db, 'setups', 'test_session_id'), 1);
        expect(typed.testSessionId, isNull);

        // Likewise for the v27 source columns.
        expect(await columnCount(db, 'setups', 'source_setup_id'), 1);
        expect(await columnCount(db, 'setups', 'source_kind'), 1);
        expect(typed.sourceSetupId, isNull);
        expect(typed.sourceKind, isNull);
        for (final table in _feedbackTables) {
          expect(await columnNames(db, table), isNotEmpty, reason: '$table missing after v$startVersion upgrade');
        }
        // Every path ends in the v30 feedback shape.
        expect(await columnNames(db, 'feedback_observations'), isEmpty);
        expect(await columnNames(db, 'feedback_comparisons'), isNot(contains('aspect')));
        expect(await columnNames(db, 'test_sessions'), isNot(contains('goal')));

        // Every path ends with exactly one v29 set-now column, whether the
        // v4/v20 recreation or the v29 step added it, and old setups have no marks.
        expect(await columnCount(db, 'setups', 'set_now_adjustment_ids'), 1);
        expect(typed.setNowAdjustmentIds, isEmpty);

        // The v28 step adds the sync tables and triggers last, so no earlier
        // step's rewrites (or the seed rows) end up in the outbox.
        for (final table in _syncTables) {
          expect(await columnNames(db, table), isNotEmpty, reason: '$table missing after v$startVersion upgrade');
        }
        final triggers = await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'trigger'").get();
        expect(
          triggers.map((r) => r.read<String>('name')).toSet(),
          {for (final trigger in syncOutboxTriggers) trigger.entityName},
        );
        expect(await db.syncDao.pendingBatch(10), isEmpty);
      });
    }
  });

  test('a failing step rolls back the whole upgrade so the retry starts clean', () async {
    // v16 rounds the seeded installation's off-minute instant; aborting that
    // update fails the upgrade after the v9 and v10 steps already ran.
    final file = await seedFileAt(8, extraStatements: [
      'CREATE TRIGGER fail_installation_update BEFORE UPDATE ON installations '
          "BEGIN SELECT RAISE(ABORT, 'boom'); END",
    ]);

    final failing = AppDatabase.forTesting(NativeDatabase(file));
    await expectLater(failing.customSelect('SELECT 1').get(), throwsA(anything));
    await failing.close();

    late int userVersion;
    late Set<String> installationColumns;
    final retry = AppDatabase.forTesting(NativeDatabase(file, setup: (raw) {
      userVersion = raw.userVersion;
      installationColumns =
          raw.select('PRAGMA table_info(installations)').map((row) => row['name'] as String).toSet();
      raw.execute('DROP TRIGGER fail_installation_update');
    }));
    addTearDown(retry.close);
    await retry.customSelect('SELECT 1').get();

    expect(userVersion, 8);
    expect(installationColumns, isNot(contains('parent_type')));
    expect(await columnNames(retry, 'installations'), contains('parent_type'));
  });
}

const _ratingV2Tables = [
  'rating_entry_values',
  'rating_entries',
  'rating_metrics',
  'ratings',
];

const _feedbackTables = [
  'feedbacks',
  'feedback_comparisons',
  'test_sessions',
];

/// The v26 to v29 shape of the tables that v30 dropped or rebuilt.
const _v29FeedbackObservations =
    'CREATE TABLE feedback_observations (feedback_id TEXT NOT NULL REFERENCES feedbacks (id) ON DELETE CASCADE, '
    'key TEXT NOT NULL, value REAL NULL, text_value TEXT NULL, PRIMARY KEY (feedback_id, key))';
const _v29FeedbackComparisons =
    'CREATE TABLE feedback_comparisons (feedback_id TEXT NOT NULL REFERENCES feedbacks (id) ON DELETE CASCADE, '
    'reference_setup_id TEXT NOT NULL REFERENCES setups (id), aspect TEXT NOT NULL, outcome INTEGER NOT NULL, '
    'PRIMARY KEY (feedback_id, reference_setup_id, aspect))';

const _syncTables = [
  'sync_outbox',
  'sync_state',
  'sync_cursors',
];

const _bikeInitialStatsColumns = [
  'initial_distance',
  'initial_elevation_gain',
  'initial_moving_time',
  'initial_elapsed_time',
  'initial_activity_count',
  'initial_kilojoules',
];

const _componentPresetKeyColumns = [
  'preset_key',
  'preset_damper_key',
];
