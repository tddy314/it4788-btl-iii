import 'package:flutter/material.dart';

import '../../core/widgets/app_network_image.dart';
import 'post_author_link.dart';
import 'post_models.dart';

/// A flat conversation row; no extra reactions or actions beyond the API.
class CommentRow extends StatelessWidget {
  const CommentRow({
    super.key,
    required this.author,
    required this.content,
    this.createdAt,
    this.deleted = false,
    this.isReply = false,
    this.status,
    this.replyCount = 0,
    this.replyKey,
    this.onReply,
    this.canDelete = false,
    this.deleting = false,
    this.deleteUnknown = false,
    this.onDelete,
    this.showThreadLine = false,
    this.onOpen,
  });

  final PostAuthor author;
  final String content;
  final DateTime? createdAt;
  final bool deleted, isReply, canDelete, deleting, deleteUnknown;
  final String? status;
  final int replyCount;
  final Key? replyKey;
  final VoidCallback? onReply, onDelete;
  final bool showThreadLine;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final name = author.name.isEmpty ? 'Người dùng' : author.name;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Stack(
        children: [
          if (showThreadLine)
            Positioned(
              left: 23,
              top: 46,
              bottom: 0,
              child: SizedBox(
                width: 1,
                child: ColoredBox(color: theme.colorScheme.outlineVariant),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PostAuthorLink(
                author: author,
                enabled: !deleted && status == null,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: AppAvatar(
                      name: name,
                      imageUrl: author.avatar,
                      size: isReply ? 30 : 38,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: PostAuthorLink(
                            author: author,
                            enabled: !deleted && status == null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  letterSpacing: -.15,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (createdAt != null && !largeText)
                          Padding(
                            padding: const EdgeInsets.only(left: 8, top: 6),
                            child: Tooltip(
                              message: postTime(createdAt),
                              child: Text(
                                _shortTime(createdAt!),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: muted,
                                ),
                              ),
                            ),
                          ),
                        if (canDelete)
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              tooltip: deleteUnknown
                                  ? 'Kiểm tra kết quả xóa'
                                  : 'Xóa bình luận',
                              onPressed: deleting ? null : onDelete,
                              icon: const Icon(Icons.more_horiz, size: 20),
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                    if (createdAt != null && largeText)
                      Tooltip(
                        message: postTime(createdAt),
                        child: Text(
                          _shortTime(createdAt!),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    InkWell(
                      onTap: deleted ? null : onOpen,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          deleted ? 'Bình luận không còn hiển thị.' : content,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 15,
                            height: 1.4,
                            letterSpacing: 0,
                            color: deleted ? muted : null,
                          ),
                        ),
                      ),
                    ),
                    if (status != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(status!, style: theme.textTheme.bodySmall),
                      )
                    else if (!deleted)
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Tooltip(
                            message: 'Phản hồi bình luận của $name',
                            child: TextButton.icon(
                              key: replyKey,
                              onPressed: onReply,
                              style: TextButton.styleFrom(
                                foregroundColor: muted,
                                padding: EdgeInsets.zero,
                                alignment: Alignment.centerLeft,
                                textStyle: theme.textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                              ),
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 18,
                              ),
                              label: Text('$replyCount'),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _shortTime(DateTime time) {
    final elapsed = DateTime.now().difference(time);
    if (elapsed.isNegative || elapsed.inMinutes < 1) return 'Vừa xong';
    if (elapsed.inHours < 1) return '${elapsed.inMinutes} phút';
    if (elapsed.inDays < 1) return '${elapsed.inHours} giờ';
    if (elapsed.inDays < 7) return '${elapsed.inDays} ngày';
    final local = time.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }
}
