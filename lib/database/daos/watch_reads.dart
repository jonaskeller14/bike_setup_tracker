import 'dart:async';

import 'package:drift/drift.dart';

extension WatchReads on DatabaseConnectionUser {
  /// Like a drift `watch()` for a result built from several queries: emits
  /// [read] on listen and again after every write to one of [tables]. As with
  /// drift, a write supersedes a read still running: only the newest read's
  /// result is emitted.
  ///
  /// [read] should start its queries at once rather than one after another,
  /// so the result arrives about as fast as a single query's. They may run on
  /// different connections of the read pool, so a write can land between
  /// them; its update then starts the read that supersedes this one.
  Stream<T> watchReads<T>(Iterable<ResultSetImplementation<dynamic, dynamic>> tables, Future<T> Function() read) {
    late final StreamController<T> controller;
    StreamSubscription<Set<TableUpdate>>? updates;
    var latest = 0;

    Future<void> reload() async {
      final current = ++latest;
      try {
        final result = await read();
        if (current == latest && !controller.isClosed) controller.add(result);
      } catch (e, s) {
        if (current == latest && !controller.isClosed) controller.addError(e, s);
      }
    }

    controller = StreamController<T>(
      onListen: () {
        updates = tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((_) => reload());
        unawaited(reload());
      },
      onCancel: () async {
        await updates?.cancel();
        await controller.close();
      },
    );
    return controller.stream;
  }
}
