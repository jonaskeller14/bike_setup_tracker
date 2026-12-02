// A test, but outside `test/`, so the analyzer does not treat it as one.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:io';

import 'package:bike_setup_tracker/database/app_database.dart';
import 'package:bike_setup_tracker/models/strava/strava_activity.dart';
import 'package:bike_setup_tracker/repositories/app_repository.dart';
import 'package:bike_setup_tracker/services/setup_resolution_service.dart';
import 'package:bike_setup_tracker/services/task_forecast_service.dart';
import 'package:bike_setup_tracker/services/trash_cleanup_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'startup_dataset.dart';

/// Times app start against [StartupDataset] on a file database opened like
/// the app opens it. Lives outside `test/`, so CI and a plain `flutter test`
/// skip it; run it with `flutter test benchmark/startup_benchmark_test.dart`.
///
/// Covers the data layer up to the point the home page can render, not
/// widget build or plugin start-up, and runs on the host VM: compare runs on
/// the same machine, not against a phone.
const _runs = 5;

/// How long without a notification counts as settled.
const _quietPeriod = Duration(milliseconds: 300);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory tempDir;
  late File dbFile;
  late StartupDataset dataset;

  AppDatabase open() => AppDatabase.forTesting(AppDatabase.openFile(dbFile));

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('startup_benchmark');
    dbFile = File(p.join(tempDir.path, 'bike_setup_tracker.sqlite'));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      (call) async => tempDir.path,
    );

    // Each run opens and closes its own connection to the one file, in turn.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    final stopwatch = Stopwatch()..start();
    dataset = StartupDataset.generate(today: DateTime.now());
    final database = open();
    final repository = AppRepository(database);
    await repository.initialDataLoaded;
    await dataset.seed(repository);
    await repository.disposeAndAwaitCancellation();
    await database.close();

    debugPrint('Dataset: ${dataset.counts.entries.map((e) => '${e.value} ${e.key}').join(', ')}');
    debugPrint(
      'Generated and seeded in ${_ms(stopwatch.elapsed)}, ${(dbFile.lengthSync() / 1e6).toStringAsFixed(1)} MB',
    );
  });

  tearDownAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProviderChannel,
      null,
    );
    await tempDir.delete(recursive: true);
  });

  test('app start', () async {
    final samples = [for (var i = 0; i < _runs; i++) await _measureStart(open())];
    _printMedians('App start, median of $_runs (min-max), ms since the repository is created:', samples);

    // Separate runs: the probe's timer slows the start down, so the timings
    // above stay comparable with rows from before it existed.
    final stallSamples = [for (var i = 0; i < _runs; i++) await _measureStart(open(), probeStalls: true)];
    _printMedians(
      'UI isolate during start, median of $_runs (min-max), ms (gaps of a ${_probeTick.inMilliseconds} ms timer):',
      [
        for (final sample in stallSamples)
          {for (final key in const ['UI blocked (stalls > 16 ms)', 'longest stall']) key: sample[key]!},
      ],
    );
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('startup queries', () async {
    final probe = open();
    final entries = await probe.taskDao.getAllEntriesBypass();
    await probe.close();
    final snapshotEntry = entries.firstWhere((e) => e.componentId != null);

    final queries = <String, Future<Object?> Function(AppDatabase)>{
      'bikes': (db) => db.bikesDao.watchAllBikes().first,
      'components': (db) => db.componentsDao.watchAllComponentsWithData().first,
      'persons': (db) => db.personsDao.watchAllPersonsWithData().first,
      'taskRules': (db) => db.taskDao.watchAllRules().first,
      'taskEntries': (db) => db.taskDao.watchAllEntries().first,
      'setups': (db) => db.setupsDao.watchAllSetupsWithValues().first,
      'feedbacks': (db) => db.feedbackDao.watchAllFeedbacksWithChildren().first,
      'testSessions': (db) => db.feedbackDao.watchAllTestSessions().first,
      'componentStats': (db) => db.stravaDao.watchComponentStats().first,
      'bikeStats': (db) => db.stravaDao.watchBikeStats().first,
      'activityBounds': (db) => db.stravaDao.watchActivityBounds().first,
      'bikeActivityRates': (db) => db.stravaDao
          .watchBikeActivityRates(
            sampleSize: TaskForecastService.sampleSize,
            maxLookback: TaskForecastService.maxLookback,
          )
          .first,
      'trash cleanup': (db) {
        // It runs at most once a day; a fresh store lets every run purge.
        SharedPreferences.setMockInitialValues({});
        return TrashCleanupService.run(db);
      },
      // What forms use for a single snapshot.
      'one task snapshot': (db) =>
          db.stravaDao.getComponentStatsAt(snapshotEntry.componentId!, snapshotEntry.dateTimeUTC),
      // What a full snapshot refresh reads, for every task entry at once.
      'all snapshot timelines': (db) => Future.wait([
        db.stravaDao.getComponentStatsTimelines({for (final entry in entries) ?entry.componentId}),
        db.stravaDao.getBikeStatsTimelines({for (final entry in entries) ?entry.bikeId}),
      ]),
    };

    debugPrint('\nStartup queries, each alone on a fresh connection, median of $_runs:');
    for (final MapEntry(key: name, value: query) in queries.entries) {
      final durations = <double>[];
      for (var i = 0; i < _runs; i++) {
        final database = open();
        // Drift reuses a live query's last result, and the first query pays
        // for opening the connection: both stay out of the number.
        await database.customSelect('SELECT 1').get();
        final stopwatch = Stopwatch()..start();
        await query(database);
        durations.add(stopwatch.elapsedMicroseconds / 1000);
        await database.close();
      }
      durations.sort();
      debugPrint('  ${name.padRight(28)} ${_fmt(durations[durations.length ~/ 2]).padLeft(7)}');
    }
    debugPrint('  (a full snapshot refresh covers ${entries.length} task entries)');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('setup resolution and save', () async {
    final editFile = File(p.join(tempDir.path, 'edit.sqlite'));
    final samples = <Map<String, double>>[];
    for (var i = 0; i < _runs; i++) {
      // A copy, so the edit doesn't reach the other tests' data.
      dbFile.copySync(editFile.path);
      final database = AppDatabase.forTesting(AppDatabase.openFile(editFile));
      final repository = AppRepository(database);
      await repository.initialize();
      await repository.initialDataLoaded;
      await _settled(repository);
      final sample = <String, double>{};

      final resolve = Stopwatch()..start();
      SetupResolutionService.resolveSetups(
        setups: repository.setups,
        bikes: repository.bikes,
        persons: repository.persons,
        components: repository.components,
      );
      sample['resolveSetups (loaded data)'] = resolve.elapsedMicroseconds / 1000;

      final history = repository.setupHistory;
      final resolved = Completer<double>();
      final save = Stopwatch()..start();
      void onNotify() {
        if (!resolved.isCompleted && !identical(repository.setupHistory, history)) {
          resolved.complete(save.elapsedMicroseconds / 1000);
        }
      }

      repository.addListener(onNotify);
      final probe = _StallProbe();
      await repository.editSetups([repository.setups.values.last.copyWith(name: 'Edited $i')]);
      sample['save one setup (resolved)'] = await resolved.future;
      await _settled(repository);
      probe.stop();
      sample['save: UI blocked'] = probe.blocked;
      sample['save: longest stall'] = probe.longest;
      samples.add(sample);

      repository.removeListener(onNotify);
      await repository.disposeAndAwaitCancellation();
      await database.close();
    }
    _printMedians('Setup resolution and saving one setup on a settled app, median of $_runs (min-max), ms:', samples);
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('strava sync', () async {
    final newest = dataset.activities.last;
    final syncs = <String, Future<void> Function(AppRepository)>{
      'one new activity': (repository) => repository.setStravaActivities([
        StravaActivity(
          id: newest.id + 1,
          name: 'Ride ${newest.id + 1}',
          athlete: newest.athlete,
          sportType: newest.sportType,
          startDate: DateTime.now(),
          startDateLocal: DateTime.now(),
          gearId: newest.gearId,
          startLat: newest.startLat,
          startLon: newest.startLon,
          distance: newest.distance,
          totalElevationGain: newest.totalElevationGain,
          movingTime: newest.movingTime,
          elapsedTime: newest.elapsedTime,
        ),
      ]),
      // What a relaunch delivers: every batch again, nothing changed.
      'unchanged re-delivery': (repository) => repository.setStravaActivities(dataset.activities),
      // What an import or a bike's initial-stats edit runs. The seed leaves
      // the snapshots empty, so this also writes every one of them.
      'full snapshot refresh': (repository) => repository.refreshTaskEntrySnapshots(),
    };

    final syncFile = File(p.join(tempDir.path, 'sync.sqlite'));
    debugPrint('\nStrava sync and snapshot refresh on a settled app, median of $_runs:');
    for (final MapEntry(key: name, value: sync) in syncs.entries) {
      final durations = <double>[];
      for (var i = 0; i < _runs; i++) {
        // A copy, so every run starts from the seeded data.
        dbFile.copySync(syncFile.path);
        final database = AppDatabase.forTesting(AppDatabase.openFile(syncFile));
        final repository = AppRepository(database);
        await repository.initialize();
        await repository.initialDataLoaded;
        await _settled(repository);
        final stopwatch = Stopwatch()..start();
        await sync(repository);
        durations.add(stopwatch.elapsedMicroseconds / 1000);
        await repository.disposeAndAwaitCancellation();
        await database.close();
      }
      durations.sort();
      debugPrint('  ${name.padRight(28)} ${_fmt(durations[durations.length ~/ 2]).padLeft(7)}');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}

/// Mirrors `main()` and `LoadingGate`: the repository subscribes on
/// construction, then the gate awaits `initialize()` and the initial data.
/// With [probeStalls], also records how long the UI isolate was blocked.
Future<Map<String, double>> _measureStart(AppDatabase database, {bool probeStalls = false}) async {
  // Trash cleanup runs at most once a day: time the launch that runs it.
  SharedPreferences.setMockInitialValues({});
  final stopwatch = Stopwatch()..start();
  double now() => stopwatch.elapsedMicroseconds / 1000;
  final probe = probeStalls ? _StallProbe() : null;

  final repository = AppRepository(database);
  var notifications = 0;
  var lastNotification = 0.0;
  // Every resolve builds a new history, so a changed one means setups were
  // resolved again. Resolves before the setups have loaded cost nothing.
  var setupResolves = 0;
  var lastHistory = repository.setupHistory;
  final statsLoaded = Completer<double>();
  void onNotify() {
    notifications++;
    lastNotification = now();
    if (!identical(repository.setupHistory, lastHistory)) {
      lastHistory = repository.setupHistory;
      if (repository.setups.isNotEmpty) setupResolves++;
    }
    if (!statsLoaded.isCompleted &&
        repository.componentStats.isNotEmpty &&
        repository.bikeStats.isNotEmpty &&
        repository.bikeActivityRates.isNotEmpty) {
      statsLoaded.complete(now());
    }
  }

  repository.addListener(onNotify);

  final sample = <String, double>{};
  await repository.initialize();
  sample['initialize'] = now();
  await repository.initialDataLoaded;
  sample['gate opens (UI mounts)'] = now();
  sample['stats loaded'] = await statsLoaded.future;

  final taskStatus = Stopwatch()..start();
  repository.actionableTaskRulesCount;
  repository.worstActionableTaskStatus;
  sample['task badge (computed once)'] = taskStatus.elapsedMicroseconds / 1000;

  while (now() - lastNotification < _quietPeriod.inMilliseconds) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  sample['settled (last notification)'] = lastNotification;
  sample['notifications'] = notifications.toDouble();
  sample['setup resolves (with setups)'] = setupResolves.toDouble();
  if (probe != null) {
    probe.stop();
    sample['UI blocked (stalls > 16 ms)'] = probe.blocked;
    sample['longest stall'] = probe.longest;
  }

  repository.removeListener(onNotify);
  await repository.disposeAndAwaitCancellation();
  await database.close();
  return sample;
}

const _probeTick = Duration(milliseconds: 1);

/// A periodic timer that records the gaps between its ticks: a gap is time
/// the UI isolate spent on other work and could not have produced a frame.
class _StallProbe {
  static const _frameBudgetMs = 16;

  final _stopwatch = Stopwatch()..start();
  late final Timer _timer;
  double _lastTick = 0;

  /// The sum of the gaps longer than a frame, in ms.
  double blocked = 0;

  /// The longest gap, in ms.
  double longest = 0;

  _StallProbe() {
    _timer = Timer.periodic(_probeTick, (_) {
      final now = _stopwatch.elapsedMicroseconds / 1000;
      final gap = now - _lastTick;
      _lastTick = now;
      if (gap > _frameBudgetMs) blocked += gap;
      if (gap > longest) longest = gap;
    });
  }

  void stop() => _timer.cancel();
}

void _printMedians(String title, List<Map<String, double>> samples) {
  debugPrint('\n$title');
  for (final phase in samples.first.keys) {
    final values = samples.map((s) => s[phase]!).toList()..sort();
    debugPrint(
      '  ${phase.padRight(28)} ${_fmt(values[values.length ~/ 2]).padLeft(7)}'
      '  (${_fmt(values.first)}-${_fmt(values.last)})',
    );
  }
}

/// Completes once the stats, which load after the gate, are in and
/// [repository] has gone [_quietPeriod] without a notification.
Future<void> _settled(AppRepository repository) async {
  while (repository.componentStats.isEmpty || repository.bikeStats.isEmpty || repository.bikeActivityRates.isEmpty) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  final stopwatch = Stopwatch()..start();
  void onNotify() => stopwatch.reset();
  repository.addListener(onNotify);
  while (stopwatch.elapsed < _quietPeriod) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  repository.removeListener(onNotify);
}

String _ms(Duration duration) => '${duration.inMilliseconds} ms';

String _fmt(double value) => value.toStringAsFixed(value < 10 ? 1 : 0);
