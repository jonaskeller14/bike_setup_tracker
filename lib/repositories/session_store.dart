import 'package:flutter/foundation.dart';

/// UI state kept in memory for the app session: reopening a page restores it,
/// an app restart starts over. Never notifies; whoever obtains a value owns
/// changing it.
///
/// Keys start with the value's type, e.g. `(AnalysisViewState, 'bike', id)`,
/// so a key always matches the type it was created with.
class SessionStore {
  final Map<Object, Object> _values = {};

  /// The value under [key], created with [create] on first use.
  T obtain<T extends Object>(Object key, T Function() create) => _values.putIfAbsent(key, create) as T;

  /// Forgets every value, e.g. so each screenshot state starts fresh.
  @visibleForTesting
  void clear() => _values.clear();
}
