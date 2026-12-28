import 'dart:io';

import '../../../../core/widgets/photo_viewer.dart';

import 'package:flutter/material.dart';

import '../../../../core/widgets/app_network_image.dart';
import '../../models/chat_message.dart';

class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.currentUserId,
    required this.onRetry,
    this.showAvatar = true,
    this.gallery,
    this.showTime = true,
    this.showStatus = true,
    this.groupedWithOlder = false,
    this.groupedWithNewer = false,
  });

  final ChatMessage message;
  final String currentUserId;
  final VoidCallback onRetry;
  final List<String> Function()? gallery;
  final bool showAvatar, showTime, showStatus;
  final bool groupedWithOlder, groupedWithNewer;

  String _formatTime(DateTime time) {
    time = time.toLocal();
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  void _showFullScreenImage(BuildContext context, String url) {
    final urls = gallery?.call() ?? [url];
    if (!urls.contains(url)) return;
    final pages = PageController(
      initialPage: urls.indexOf(url).clamp(0, urls.length),
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: Stack(
          children: [
            PageView.builder(
              controller: pages,
              itemCount: urls.length,
              itemBuilder: (context, index) {
                final url = urls[index];
                final isLocal =
                    !url.startsWith('https://') && !url.startsWith('http://');
                return SwipePhoto(
                  child: isLocal
                      ? Image.file(
                          File(url),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.broken_image,
                            size: 64,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        )
                      : AppNetworkImage(url: url, fit: BoxFit.contain),
                );
              },
            ),
            const Positioned(
              top: 8,
              right: 12,
              child: SafeArea(child: PhotoCloseButton()),
            ),
          ],
        ),
      ),
    ).whenComplete(pages.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final isMine = message.isMine(currentUserId);
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(12, groupedWithOlder ? 2 : 10, 12, 2),
      child: Row(
        mainAxisAlignment: isMine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMine) ...[
            if (showAvatar || message.revoked)
              AppAvatar(
                imageUrl: message.avatarUrl,
                name: message.senderName,
                size: 28,
              )
            else
              const SizedBox(width: 28),
            const SizedBox(width: 8),
          ],

          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.76,
              ),
              child: Column(
                crossAxisAlignment: isMine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (message.reply case final quote?)
                    Container(
                      margin: const EdgeInsets.only(bottom: 3),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!quote.unavailable && quote.sender.isNotEmpty)
                            Text(
                              quote.sender,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          Text(
                            quote.unavailable
                                ? 'Tin nhắn không còn hiển thị'
                                : quote.preview.isEmpty
                                ? 'Tin nhắn đính kèm'
                                : quote.preview,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  Container(
                    padding:
                        !message.revoked &&
                            message.messageType != MessageType.text
                        ? const EdgeInsets.all(4)
                        : const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                    decoration: BoxDecoration(
                      color: isMine
                          ? null
                          : theme.colorScheme.surfaceContainerHighest,
                      gradient: isMine
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: theme.brightness == Brightness.dark
                                  ? const [Color(0xffc8f1ff), Color(0xff89d6ff)]
                                  : const [
                                      Color(0xff244764),
                                      Color(0xff122232),
                                    ],
                            )
                          : null,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(
                          !isMine && groupedWithOlder ? 6 : 22,
                        ),
                        topRight: Radius.circular(
                          isMine && groupedWithOlder ? 6 : 22,
                        ),
                        bottomLeft: Radius.circular(
                          !isMine && groupedWithNewer ? 6 : 22,
                        ),
                        bottomRight: Radius.circular(
                          isMine && groupedWithNewer ? 6 : 22,
                        ),
                      ),
                    ),
                    child:
                        !message.revoked &&
                            message.messageType != MessageType.text
                        ? _buildImageContent(context)
                        : Text(
                            message.revoked
                                ? (isMine
                                      ? 'Bạn đã xóa một tin nhắn'
                                      : 'Tin nhắn đã được thu hồi.')
                                : message.content,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: isMine
                                  ? theme.colorScheme.surface
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                  ),
                  if (showTime || showStatus) const SizedBox(height: 3),

                  // Trạng thái tin nhắn & Thời gian
                  Wrap(
                    alignment: isMine ? WrapAlignment.end : WrapAlignment.start,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      if (showTime)
                        Text(
                          _formatTime(message.createdAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      if (isMine && showStatus) ...[_buildStatusIcon(context)],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageContent(BuildContext context) {
    final mediaUrl = message.mediaUrls.isNotEmpty
        ? message.mediaUrls.first
        : '';
    final isLocal =
        mediaUrl.isNotEmpty &&
        !mediaUrl.startsWith('http://') &&
        !mediaUrl.startsWith('https://');

    return GestureDetector(
      onTap: () {
        if (mediaUrl.isNotEmpty) {
          _showFullScreenImage(context, mediaUrl);
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220, maxHeight: 220),
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              isLocal
                  ? Image.file(
                      File(mediaUrl),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image, size: 48),
                    )
                  : AppNetworkImage(
                      url: mediaUrl,
                      fit: BoxFit.cover,
                      width: 220,
                      height: 180,
                    ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.only(right: 6, top: 6, bottom: 6),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.scrim
                          .withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.fullscreen,
                      size: 16,
                      color: Theme.of(context).colorScheme.onInverseSurface,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIcon(BuildContext context) {
    return switch (message.status) {
      MessageStatus.unconfirmed => Tooltip(
        message: 'Chưa gửi được',
        child: TextButton.icon(
          onPressed: onRetry,
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            textStyle: Theme.of(context).textTheme.labelSmall,
          ),
          icon: const Icon(Icons.help_outline, size: 13),
          label: const Text('Chưa gửi được'),
        ),
      ),
      MessageStatus.sending => const Icon(Icons.schedule_rounded, size: 12),
      MessageStatus.sent =>
        message.isRead
            ? Text(
                'Đã xem',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            : const SizedBox.shrink(),
      MessageStatus.failed => GestureDetector(
        onTap: onRetry,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 13,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 2),
            Text(
              'Chưa gửi được',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    };
  }
}
