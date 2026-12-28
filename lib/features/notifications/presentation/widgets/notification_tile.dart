import 'package:flutter/material.dart';

import '../../../../core/widgets/app_network_image.dart';
import '../../models/notification_item.dart';

class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    required this.onTap,
  });

  final NotificationItem notification;
  final VoidCallback onTap;

  String _formatRelativeTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inSeconds < 60) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    if (diff.inDays < 7) return '${diff.inDays} ngày trước';
    return '${time.day}/${time.month}/${time.year}';
  }

  IconData _iconForType(String type) => switch (type.toUpperCase()) {
    'POST_LIKE' || 'LIKE' => Icons.thumb_up_alt_rounded,
    'NEW_COMMENT' ||
    'COMMENT_REPLY' ||
    'POST_COMMENT' ||
    'COMMENT' => Icons.chat_bubble_outline_rounded,
    'SESSION_APPROVED' ||
    'SESSION_REJECTED' ||
    'QUESTION_SESSION' ||
    'QUESTION_APPROVED' => Icons.school_outlined,
    'FRIEND_REQUEST' ||
    'FRIEND_ACCEPT' ||
    'FRIEND_ACCEPTED' => Icons.person_add_outlined,
    'EARNED_BADGE' || 'BADGE_REVOKED' => Icons.military_tech_outlined,
    'NEW_MESSAGE' || 'CHAT' => Icons.mail_outline_rounded,
    _ => Icons.notifications_none_rounded,
  };

  Color _iconColorForType(BuildContext context, String type) {
    final theme = Theme.of(context);
    return switch (type.toUpperCase()) {
      'NEW_COMMENT' ||
      'COMMENT_REPLY' ||
      'POST_COMMENT' ||
      'COMMENT' => theme.colorScheme.secondary,
      'SESSION_APPROVED' || 'QUESTION_APPROVED' => theme.colorScheme.tertiary,
      'SESSION_REJECTED' || 'MODERATION_NOTICE' => theme.colorScheme.error,
      'NEW_MESSAGE' || 'CHAT' => theme.colorScheme.primary,
      _ => theme.colorScheme.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUnread = !notification.isRead;
    final actor = notification.actor;
    final name = actor?.fullName.trim() ?? '';
    final text =
        (notification.body.isNotEmpty ? notification.body : notification.title)
            .trimLeft();
    final remainder =
        name.isNotEmpty && (text == name || text.startsWith('$name '))
        ? text.substring(name.length).trimLeft()
        : text;

    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surface,
      child: InkWell(
        borderRadius: BorderRadius.zero,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AppAvatar(
                    imageUrl: actor?.avatarUrl ?? notification.iconUrl,
                    name: actor?.fullName ?? '',
                    size: 40,
                  ),
                  Positioned(
                    bottom: -2,
                    right: -2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Icon(
                        _iconForType(notification.type),
                        size: 14,
                        color: _iconColorForType(context, notification.type),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          if (name.isNotEmpty)
                            TextSpan(
                              text: remainder.isEmpty ? name : '$name ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          TextSpan(
                            text: remainder,
                            style: TextStyle(
                              fontWeight: isUnread
                                  ? FontWeight.w500
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notification.dateLabel == null
                          ? _formatRelativeTime(notification.createdAt)
                          : '${notification.dateLabel}: ${_formatRelativeTime(notification.createdAt)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),

              if (isUnread) ...[
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(Icons.circle, size: 7, color: Color(0xFFEF3340)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
