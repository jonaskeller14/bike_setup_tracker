import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/entity_names.dart';
import '../l10n/l10n.dart';
import '../models/bike.dart';
import '../models/setup.dart';
import '../pages/forms/setup_page.dart';
import '../repositories/app_repository.dart';
import '../services/share_service.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/sheets/set_tags_bulk.dart';
import 'attachment_actions.dart';
import 'bike_actions.dart';
import 'carry_over_actions.dart';
import 'component_actions.dart';
import 'test_session_actions.dart';
import 'to_text.dart';

class SetupActions {
  static Future<void> addSetup(
    BuildContext context, {
    DateTime? initialDateTimeLocal,
    Bike? initialBike,
    bool openRiderTab = false,
  }) async {
    final appRepository = context.read<AppRepository>();

    if (appRepository.bikes.values.isEmpty) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          context,
          context.l10n.setupActionBikeRequired,
          action: AppSnackBarAction(
            label: context.l10n.snackbarAdd,
            onPressed: () => BikeActions.addBike(context),
          ),
        ),
      );
      return;
    }
    if (appRepository.components.values.isEmpty) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          context,
          context.l10n.setupActionComponentRequired,
          action: AppSnackBarAction(
            label: context.l10n.snackbarAdd,
            onPressed: () => ComponentActions.addComponent(context),
          ),
        ),
      );
      return;
    }

    final bikeId = initialBike?.id ?? TestSessionActions.activeBikeId(appRepository);
    if (!await TestSessionActions.ensureNoRunningSession(context, bikeId: bikeId) || !context.mounted) return;

    final newSetup = await Navigator.push<Setup>(
      context,
      MaterialPageRoute(
        builder: (context) => SetupPage.add(
          initialDateTimeUtc: initialDateTimeLocal?.toUtc(),
          initialDateTimeLocal: initialDateTimeLocal,
          initialBike: initialBike,
          openRiderTab: openRiderTab,
        ),
      ),
    );
    if (newSetup == null) return;

    await appRepository.addSetups([newSetup]);
  }

  static Future<void> editSetup(BuildContext context, {required Setup setup}) async {
    final appRepository = context.read<AppRepository>();

    final editedSetup = await Navigator.push<Setup>(
      context,
      MaterialPageRoute(builder: (context) => SetupPage.edit(setup: setup)),
    );
    if (editedSetup == null) return;

    await appRepository.editSetups([editedSetup]);
    await AttachmentActions.deleteUnsaved(setup.attachments, saved: editedSetup.attachments);
    if (!context.mounted) return;
    await TestSessionActions.offerLockCorrection(context, edited: editedSetup);
  }

  static Future<Setup?> duplicateSetup(BuildContext context, {required Setup setup}) async {
    final appRepository = context.read<AppRepository>();
    // Restoring a run of a running session is another run, e.g. to ride an
    // earlier one again.
    final session = appRepository.testSessions[setup.testSessionId];
    if (session != null && session.isRunning) {
      return TestSessionActions.addRun(context, session: session, source: setup);
    }
    if (!await TestSessionActions.ensureNoRunningSession(context, bikeId: setup.bike) || !context.mounted) return null;
    return restoreCopy(context, setup: setup);
  }

  /// The form of a copy of [setup] stamped now, which records it as a normal
  /// setup. The caller makes sure no session runs on the bike.
  static Future<Setup?> restoreCopy(BuildContext context, {required Setup setup}) async {
    final appRepository = context.read<AppRepository>();
    final carryOver = await CarryOverActions.confirm(context, setup: setup);
    if (!context.mounted) return null;

    final deepCopied = setup.deepCopy();
    final copiedAttachments = await AttachmentActions.copyAttachmentFiles(deepCopied.attachments);

    if (!context.mounted) {
      await AttachmentActions.deleteAttachmentFiles(copiedAttachments);
      return null;
    }

    final newSetup = await Navigator.push<Setup>(
      context,
      MaterialPageRoute(
        builder: (context) => SetupPage.restore(
          setup: deepCopied.copyWith(
            bikeAdjustmentValues: carryOver?.applyTo(deepCopied.bikeAdjustmentValues) ?? deepCopied.bikeAdjustmentValues,
            attachments: copiedAttachments,
            sourceSetupId: setup.id,
            sourceKind: SetupSourceKind.restore,
          ),
        ),
      ),
    );
    if (newSetup != null) await appRepository.addSetups([newSetup]);
    await AttachmentActions.deleteUnsaved(copiedAttachments, saved: newSetup?.attachments);
    return newSetup;
  }

  static Future<void> toggleBookmark(BuildContext context, {required Setup setup}) async {
    final appRepository = context.read<AppRepository>();

    unawaited(HapticFeedback.selectionClick());
    await appRepository.editSetups([setup.copyWith(isBookmarked: !setup.isBookmarked)]);
  }

  static Future<void> toggleBookmarks(BuildContext context, {required Iterable<String> setupIds}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);

    final setups = setupIds.map((id) => appRepository.setups[id]).whereType<Setup>().toList();
    if (setups.isEmpty) return;

    final bookmark = !setups.every((setup) => setup.isBookmarked);
    final originals = setups.where((setup) => setup.isBookmarked != bookmark).toList();

    unawaited(HapticFeedback.selectionClick());
    await appRepository.editSetups(originals.map((setup) => setup.copyWith(isBookmarked: bookmark)));

    if (!context.mounted) return;
    messenger.showAppSnackBar(
      AppSnackBar.success(
        context,
        bookmark
            ? context.l10n.setupsBookmarked(originals.length)
            : context.l10n.setupsBookmarkRemoved(originals.length),
        duration: const Duration(seconds: 5),
        action: AppSnackBarAction(
          label: context.l10n.undo,
          onPressed: () async => appRepository.editSetups(originals),
        ),
      ),
    );
  }

  static Future<bool> setSetupsTags(BuildContext context, {required Iterable<String> setupIds}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);

    final setups = setupIds.map((id) => appRepository.setups[id]).whereType<Setup>().toList();
    if (setups.isEmpty) return false;

    final changes = await showSetTagsBulkSheet(
      context: context,
      itemTags: setups.map((setup) => setup.tags).toList(),
      availableTags: appRepository.setupTags,
      title: context.l10n.setupSetTagsTitle,
      subtitle: context.l10n.setupTagsSubtitle,
      applyLabel: context.l10n.setupApplyTags(setups.length),
    );
    if (changes == null) return false;

    final originals = <Setup>[];
    final updated = <Setup>[];
    for (final setup in setups) {
      final newTags = changes.apply(setup.tags);
      if (setEquals(newTags, setup.tags)) continue;
      originals.add(setup);
      updated.add(setup.copyWith(tags: newTags));
    }
    if (updated.isEmpty) return true;

    await appRepository.editSetups(updated);

    if (!context.mounted) return true;
    messenger.showAppSnackBar(
      AppSnackBar.success(
        context,
        context.l10n.setupTagsUpdated(updated.length),
        duration: const Duration(seconds: 5),
        action: AppSnackBarAction(
          label: context.l10n.undo,
          onPressed: () async => appRepository.editSetups(originals),
        ),
      ),
    );
    return true;
  }

  static Future<void> removeSetup(BuildContext context, {required Setup setup}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);

    unawaited(HapticFeedback.mediumImpact());
    await appRepository.removeSetups([setup]);

    if (!context.mounted) return;
    messenger.showAppSnackBar(
      AppSnackBar.info(
        context,
        context.l10n.setupMovedToTrash(setup.label(context.l10n)),
        duration: const Duration(seconds: 5),
        action: AppSnackBarAction(
          label: context.l10n.undo,
          onPressed: () async => appRepository.restoreSetups([setup]),
        ),
      ),
    );
  }

  static Future<void> restoreSetup(BuildContext context, {required Setup setup}) async {
    final appRepository = context.read<AppRepository>();
    final messenger = ScaffoldMessenger.of(context);

    await appRepository.restoreSetups([setup]);

    if (!context.mounted) return;
    messenger.showAppSnackBar(
      AppSnackBar.info(
        context,
        context.l10n.setupRestoredFromTrash(setup.label(context.l10n)),
        duration: const Duration(seconds: 5),
        action: AppSnackBarAction(
          label: context.l10n.undo,
          onPressed: () async => appRepository.removeSetups([setup]),
        ),
      ),
    );
  }

  static Future<void> shareSetup(BuildContext context, {required Setup setup}) async {
    final String content = setupToText(
      context: context,
      setup: setup,
    );

    await ShareService.shareText(
      context: context,
      text: content,
    );
  }
}
