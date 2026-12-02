import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import 'attachment_storage_service.dart';
import 'sync/attachment_sync.dart';

class TrashCleanupService {
  static const Duration retention = Duration(days: 30);
  static const Duration frequency = Duration(days: 1);

  /// An unlinked file younger than this may belong to a form that has picked
  /// it but not saved yet.
  static const Duration unlinkedFileMinAge = Duration(hours: 24);
  static const String _lastRunKey = 'trashCleanup.lastRunAt';

  /// Purges trash older than [retention], then deletes the attachment files no
  /// row references any more: those of the purged rows, and unlinked ones once
  /// they are older than [unlinkedFileMinAge]. The purged rows' files also go
  /// from the cloud, which every device does for itself. Only those: a file no
  /// local row references may still belong to a record another device just added.
  ///
  /// Runs at most once per [frequency].
  static Future<void> run(AppDatabase database, {DateTime? now}) async {
    final runAt = (now ?? DateTime.now()).toUtc();
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastRun = DateTime.tryParse(prefs.getString(_lastRunKey) ?? '');
      // A run dated in the future (the clock was set back) doesn't hold it off.
      if (lastRun != null && !lastRun.isAfter(runAt) && runAt.difference(lastRun) < frequency) return;

      // An empty database does not mean the files are unwanted: a failed legacy
      // migration boots into one, and a later restore still needs its files.
      if (!await database.watchHasUserData().first) return;

      final before = await database.referencedAttachmentFilenames();
      await database.purgeTrash(runAt.subtract(retention));
      final referenced = await database.referencedAttachmentFilenames();
      final purged = before.difference(referenced);
      final storage = AttachmentStorageService();
      await storage.deleteFiles(purged);
      await storage.deleteUnreferenced(referenced, createdBefore: runAt.subtract(unlinkedFileMinAge));
      await AttachmentDeleteQueue.add(purged);
      await prefs.setString(_lastRunKey, runAt.toIso8601String());
    } catch (e, st) {
      debugPrint('Trash cleanup failed: $e\n$st');
    }
  }
}
