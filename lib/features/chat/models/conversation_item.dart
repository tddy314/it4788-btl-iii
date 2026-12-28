import '../../../core/errors/app_failure.dart';

class ConversationItem {
  const ConversationItem({
    required this.conversationId,
    required this.type,
    required this.displayName,
    this.displayAvatarUrl,
    this.lastMessageContent,
    this.ownRecall = false,
    this.lastMessageId,
    this.unreadCount = 0,
    this.updatedAt,
    this.partnerId,
  });

  final String conversationId;
  final String type;
  final String displayName;
  final String? displayAvatarUrl;
  final String? lastMessageContent;
  final bool ownRecall;
  final String? lastMessageId;
  final int unreadCount;
  final DateTime? updatedAt;
  final String? partnerId;

  ConversationItem copyWith({
    String? partnerId,
    String? lastMessageContent,
    bool? ownRecall,
    String? lastMessageId,
    int? unreadCount,
    DateTime? updatedAt,
  }) => ConversationItem(
    conversationId: conversationId,
    type: type,
    displayName: displayName,
    displayAvatarUrl: displayAvatarUrl,
    lastMessageContent: lastMessageContent ?? this.lastMessageContent,
    ownRecall: ownRecall ?? this.ownRecall,
    lastMessageId: lastMessageId ?? this.lastMessageId,
    unreadCount: unreadCount ?? this.unreadCount,
    updatedAt: updatedAt ?? this.updatedAt,
    partnerId: partnerId ?? this.partnerId,
  );

  factory ConversationItem.fromJson(
    Map<String, dynamic> json, {
    String? currentUserId,
  }) {
    final lastMsg = json['last_message'] as Map<String, dynamic>?;
    final unreadRaw = json['unread_count'];
    final unread = unreadRaw is num
        ? unreadRaw.toInt()
        : int.tryParse(unreadRaw?.toString() ?? '0') ?? 0;

    DateTime? parseDate(dynamic raw) {
      if (raw == null) return null;
      return DateTime.tryParse(raw.toString());
    }

    String? resolvedName =
        (json['display_name'] as String?) ?? (json['name'] as String?);
    String? resolvedAvatar =
        (json['display_avatar_url'] as String?) ??
        (json['avatar_url'] as String?);
    String? resolvedPartnerId = json['partner_id']?.toString();

    // Khi gọi POST /conversations/direct, server trả ConversationDetailDto kèm members
    final members = json['members'];
    if (members is List && members.isNotEmpty) {
      Map<String, dynamic>? partner;
      for (final m in members) {
        if (m is Map<String, dynamic>) {
          final uid = m['user_id']?.toString();
          if (currentUserId == null || uid != currentUserId) {
            partner = m;
            break;
          }
        }
      }
      partner ??= members.whereType<Map<String, dynamic>>().firstOrNull;
      if (partner != null) {
        resolvedName ??= partner['full_name'] as String?;
        resolvedAvatar ??= partner['avatar_url'] as String?;
        resolvedPartnerId ??= partner['user_id']?.toString();
      }
    }

    return ConversationItem(
      conversationId: json['conversation_id']?.toString() ?? '',
      type: json['type'] as String? ?? 'DIRECT',
      displayName: (resolvedName != null && resolvedName.isNotEmpty)
          ? resolvedName
          : 'Cuộc trò chuyện',
      displayAvatarUrl: resolvedAvatar,
      ownRecall: json['local_own_recall'] == true,
      lastMessageContent: lastMsg?['revoked'] == true
          ? (currentUserId != null &&
                    lastMsg?['sender_id']?.toString() == currentUserId
                ? 'Bạn đã xóa một tin nhắn'
                : 'Tin nhắn đã được thu hồi.')
          : switch (lastMsg?['content']) {
              final String content when content.trim().isNotEmpty => content,
              _ => switch (lastMsg?['message_type']) {
                'GIF' => '[GIF]',
                'IMAGE' => '[Hình ảnh]',
                'VIDEO' => '[Video]',
                _ => null,
              },
            },
      lastMessageId: (lastMsg?['message_id'] ?? lastMsg?['id'])?.toString(),
      unreadCount: unread,
      updatedAt: parseDate(json['updated_at'] ?? lastMsg?['created_at']),
      partnerId: resolvedPartnerId,
    );
  }

  Map<String, dynamic> toJson() => {
    'conversation_id': conversationId,
    'type': type,
    'display_name': displayName,
    'display_avatar_url': displayAvatarUrl,
    if (ownRecall) 'local_own_recall': true,
    'last_message': {
      if (lastMessageId != null) 'message_id': lastMessageId,
      if (lastMessageContent != null) 'content': lastMessageContent,
    },
    'unread_count': unreadCount,
    'updated_at': updatedAt?.toIso8601String(),
    if (partnerId != null) 'partner_id': partnerId,
  };
}

class ConversationListResponse {
  const ConversationListResponse({
    required this.items,
    this.after,
    this.nextCursor,
    this.hasNext = false,
  });

  final List<ConversationItem> items;
  final String? after;
  final String? nextCursor;
  final bool hasNext;

  factory ConversationListResponse.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic> || raw['items'] is! List) {
      throw AppFailure.invalidData;
    }

    final rawItems = raw['items'];
    final list = <ConversationItem>[];
    if (rawItems is List) {
      for (final item in rawItems) {
        if (item is Map<String, dynamic>) {
          list.add(ConversationItem.fromJson(item));
        }
      }
    }

    final pagination = raw['pagination'] as Map<String, dynamic>?;

    return ConversationListResponse(
      items: list,
      after: pagination?['after']?.toString(),
      nextCursor: raw['next_cursor'] as String?,
      hasNext: pagination?['has_next'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    'pagination': {'after': after, 'has_next': hasNext},
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}

class ChatPartnerSummary {
  const ChatPartnerSummary({
    required this.userId,
    required this.fullName,
    this.avatarUrl,
    this.studentCode,
    this.subtitle,
  });

  final String userId;
  final String fullName;
  final String? avatarUrl;
  final String? studentCode;
  final String? subtitle;

  factory ChatPartnerSummary.fromJson(Map<String, dynamic> json) =>
      ChatPartnerSummary(
        userId: json['user_id']?.toString() ?? '',
        fullName: json['full_name'] as String? ?? 'Người dùng',
        avatarUrl: json['avatar_url'] as String?,
        studentCode: json['student_lecturer_code'] as String?,
        subtitle: json['school_faculty'] as String?,
      );
}
