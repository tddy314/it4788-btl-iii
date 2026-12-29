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
    isDismissible: true,
    enableDrag: false,
    clipBehavior: Clip.antiAlias,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: NotificationListener<DraggableScrollableNotification>(
        onNotification: (event) {
          if (event.depth == 0 &&
              event.extent <= event.minExtent &&
              ModalRoute.of(context)?.isCurrent == true) {
            Navigator.of(context).maybePop();
          }
          return false;
        },
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: .90,
          minChildSize: .55,
          maxChildSize: .98,
          shouldCloseOnMinExtent: false,
          builder: (context, scroll) {
            double distance = 0;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: (_) => distance = 0,
              onVerticalDragUpdate: (details) => distance += details.delta.dy,
              onVerticalDragEnd: (details) {
                if (distance > 72 || (details.primaryVelocity ?? 0) > 700) {
                  Navigator.of(context).maybePop();
                }
              },
              child: Column(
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
            );
          },
        ),
      ),
    ),
  );
  return session.tokens?.userId == userId ? result : null;
}
