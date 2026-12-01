import 'package:flutter/material.dart';

import 'comments_screen.dart';

/// A non-modal sheet keeps the exposed part of the post scrollable.
PersistentBottomSheetController showPostComments(
  BuildContext context, {
  required int postId,
  VoidCallback? onMutation,
}) {
  late PersistentBottomSheetController sheet;
  sheet = Scaffold.of(context).showBottomSheet(
    (_) => DraggableScrollableSheet(
      initialChildSize: .76,
      minChildSize: .28,
      maxChildSize: .92,
      expand: false,
      shouldCloseOnMinExtent: false,
      builder: (_, scroll) => CommentsScreen(
        postId: postId,
        embedded: true,
        scrollController: scroll,
        onClose: () => sheet.close(),
        onMutation: onMutation,
      ),
    ),
    showDragHandle: false,
    enableDrag: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    clipBehavior: Clip.antiAlias,
  );
  return sheet;
}
