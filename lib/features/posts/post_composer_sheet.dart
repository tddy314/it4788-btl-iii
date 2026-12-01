import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import 'post_composer_screen.dart';

/// All entry points share the same durable, account-scoped composer.
Future<int?> showPostComposer(BuildContext context) async {
  final session = AppScope.of(context).session;
  final userId = session.tokens?.userId;
  if (userId == null) return null;
  final result = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    clipBehavior: Clip.antiAlias,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .90,
        minChildSize: .55,
        maxChildSize: .98,
        shouldCloseOnMinExtent: false,
        builder: (context, scroll) => Column(
          children: [
            Center(
              child: Container(
                width: 32,
                height: 4,
                margin: const EdgeInsets.only(top: 8, bottom: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: PostComposerScreen(
                inSheet: true,
                scrollController: scroll,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return session.tokens?.userId == userId ? result : null;
}
