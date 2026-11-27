import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/entity_names.dart';
import '../../l10n/l10n.dart';
import '../../models/bike.dart';
import '../../models/feedback/test_session.dart';
import '../../repositories/app_repository.dart';
import '../../utils/test_session_actions.dart';
import 'sheet_header.dart';

/// One of several running [sessions], each with its bike and the step it
/// waits for.
Future<TestSession?> showPickTestSessionSheet(BuildContext context, {required List<TestSession> sessions}) {
  return showModalBottomSheet<TestSession>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) {
      final appRepository = context.watch<AppRepository>();
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SheetHeader(title: context.l10n.testSessionPickSession, leadingIcon: const Icon(TestSession.iconData)),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final session in sessions)
                    ListTile(
                      key: ValueKey(session.id),
                      leading: const Icon(Bike.iconData),
                      title: Text(session.label(context.l10n), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [
                          appRepository.bikes[session.bike]?.name ?? context.l10n.bikeNotFound,
                          TestSessionActions.stepsFor(appRepository, session, context.l10n).primary.label,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16.0),
                      onTap: () => Navigator.pop(context, session),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
