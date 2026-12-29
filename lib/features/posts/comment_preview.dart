import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/widgets/app_network_image.dart';
import 'post_comment_icon.dart';
import 'paged_controller.dart';
import 'post_models.dart';
import 'posts_repository.dart';

/// One direct reply, never a recursively rendered tree. The API has no ranking.
class CommentPreview extends StatefulWidget {
  const CommentPreview({
    super.key,
    required this.postId,
    this.parentId,
    required this.onOpen,
  });
  final int postId;
  final int? parentId;
  final ValueChanged<PostComment> onOpen;

  @override
  State<CommentPreview> createState() => _CommentPreviewState();
}

class _CommentPreviewState extends State<CommentPreview> {
  PagedController<PostComment>? _list;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list != null) return;
    final dependencies = AppScope.of(context);
    final repository = PostsRepository(dependencies.api);
    _list = PagedController<PostComment>(
      session: dependencies.session,
      id: (c) => c.id,
      fetch: (_, cancel) => repository.comments(
        widget.postId,
        parent: widget.parentId,
        sort: 'newest',
        limit: 1,
        cancel: cancel,
      ),
    )..addListener(_changed);
    // Bundled replies have no documented ordering or completeness guarantee.
    unawaited(_list!.start());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _list?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null ||
        !list.active ||
        (list.failure != null && accessRevoked(list.failure!))) {
      return const SizedBox.shrink();
    }
    final comment = list.items.isEmpty ? null : list.items.first;
    if (comment == null || comment.deleted) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 24),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: InkWell(
          onTap: () => widget.onOpen(comment),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppAvatar(
                  name: comment.author.name,
                  imageUrl: comment.author.avatar,
                  size: 26,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        comment.author.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Text(
                        comment.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Semantics(
                        label: 'Số lượt trả lời: ${comment.replyCount}',
                        excludeSemantics: true,
                        child: Row(
                          key: ValueKey('preview-replies-${comment.id}'),
                          children: [
                            const PostCommentIcon(size: 20),
                            const SizedBox(width: 6),
                            Text(
                              '${comment.replyCount}',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
