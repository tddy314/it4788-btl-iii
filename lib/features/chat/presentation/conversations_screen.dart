import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

import '../../../app/reconnect.dart';
import '../../../core/widgets/app_glass_surface.dart';

import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/app_states.dart';
import '../controllers/conversations_controller.dart';
import '../controllers/chat_inbox_session.dart';
import '../data/chat_repository.dart';
import '../models/conversation_item.dart';
import 'widgets/new_chat_sheet.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen>
    with Reconnect<ConversationsScreen> {
  @override
  void onReconnect() {
    _controller?.refresh();
  }

  ConversationsController? _controller;
  ChatRepository? _repository;
  String _currentUserId = 'anonymous';
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _initialized = false;
  bool _isOpeningChat = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final deps = AppScope.of(context);
      _currentUserId = deps.session.tokens?.userId ?? 'anonymous';

      final repository = ChatRepository(
        api: deps.api,
        cache: deps.cache,
        mediaUploadService: deps.mediaUpload,
        privateStore: deps.drafts,
        stompClient: ChatInboxScope.maybeOf(context)?.socketLease(),
        wsUrl: Uri.parse(deps.config.normalizedBaseUrl)
            .resolve('ws')
            .replace(scheme: 'wss')
            .toString(),
      );
      _repository = repository;

      _controller = ConversationsController(
        repository: repository,
        userId: _currentUserId,
        isCurrent: () => repository.isActive,
      )..initialize();

      _scrollController.addListener(_onScroll);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _controller?.loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _controller?.dispose();
    _repository?.dispose();
    super.dispose();
  }

  Future<void> _navigateToConversation(ConversationItem conv) async {
    _repository?.stomp?.disconnect();
    await Navigator.of(context).pushNamed(
      '/chat',
      arguments: {
        'conversationId': conv.conversationId,
        'partnerId': conv.partnerId,
        'direct': conv.type == 'DIRECT',
        'partnerName': conv.displayName,
        'partnerAvatarUrl': conv.displayAvatarUrl,
      },
    );
    if (mounted) {
      await _controller?.refresh();
    }
  }

  Future<void> _openNewChatSheet(BuildContext context) async {
    final repo = _repository;
    if (repo == null) return;
    final conv = await showModalBottomSheet<ConversationItem>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          NewChatSheet(repository: repo, currentUserId: _currentUserId),
    );
    if (conv != null && mounted) {
      await _navigateToConversation(conv);
    }
  }

  Future<void> _startDirectChatWithFriend(ChatPartnerSummary friend) async {
    final repo = _repository;
    if (repo == null || _isOpeningChat) return;
    setState(() => _isOpeningChat = true);
    try {
      final conv = await repo.createDirectConversation(
        friend.userId,
        currentUserId: _currentUserId,
      );
      if (mounted) {
        await _navigateToConversation(conv);
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể mở cuộc trò chuyện với bạn bè này.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningChat = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return const Scaffold(
        body: SafeArea(child: AppLoadingState(message: 'Đang tải…')),
      );
    }

    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final query = _searchQuery.trim().toLowerCase();
        final filteredItems = query.isEmpty
            ? controller.items
            : controller.items
                  .where(
                    (item) => item.displayName.toLowerCase().contains(query),
                  )
                  .toList();
        final filteredFriends = query.isEmpty
            ? controller.friends
            : controller.friends
                  .where(
                    (friend) =>
                        friend.fullName.toLowerCase().contains(query) ||
                        (friend.studentCode?.toLowerCase().contains(query) ??
                            false),
                  )
                  .toList();

        return Scaffold(
          appBar: AppBar(
            centerTitle: true,

            title: Text('Tin nhắn', style: theme.textTheme.headlineSmall),
            actions: [
              GlassAction(
                tooltip: 'Cuộc trò chuyện mới',
                icon: const Icon(Icons.edit_square, size: 20),
                onPressed: () => _openNewChatSheet(context),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: Column(
            children: [
              if (_isOpeningChat) const AppLoadingLine(),
              // Thanh tìm kiếm nhanh bạn bè và cuộc trò chuyện
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: AppGlassSurface(
                  corner: 14,
                  child: TextField(
                    controller: _searchController,
                    style: theme.textTheme.bodyMedium,
                    textAlignVertical: TextAlignVertical.center,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Tìm cuộc trò chuyện',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: false,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),

              if (query.isNotEmpty && filteredFriends.isNotEmpty)
                _buildFriendsStrip(context, filteredFriends),

              // Danh sách hội thoại
              Expanded(
                child: _buildList(
                  context,
                  controller,
                  filteredItems,
                  hasFriends: filteredFriends.isNotEmpty,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFriendsStrip(
    BuildContext context,
    List<ChatPartnerSummary> friends,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Text(
            'Bạn bè (${friends.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: friends.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final friend = friends[index];
              return SizedBox(
                width: 64,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _isOpeningChat
                      ? null
                      : () => _startDirectChatWithFriend(friend),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppAvatar(
                        imageUrl: friend.avatarUrl,
                        name: friend.fullName,
                        size: 48,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        friend.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }

  Widget _buildList(
    BuildContext context,
    ConversationsController controller,
    List<ConversationItem> items, {
    required bool hasFriends,
  }) {
    if (controller.isLoading && items.isEmpty) {
      return const AppLoadingState(message: 'Đang tải…');
    }

    if (controller.errorMessage != null && items.isEmpty) {
      return AppErrorState(
        message: controller.errorMessage!,
        onRetry: () => controller.fetchFirstPage(),
      );
    }

    if (items.isEmpty) {
      if (controller.hasNext) {
        return SqbRefresh(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Chưa có hội thoại phù hợp trong phần đã tải.'),
              ),
              TextButton(
                onPressed: controller.isLoadingMore
                    ? null
                    : controller.loadMore,
                child: Text(
                  controller.isLoadingMore ? 'Đang tải…' : 'Tải thêm hội thoại',
                ),
              ),
            ],
          ),
        );
      }
      if (hasFriends) {
        final theme = Theme.of(context);
        return SqbRefresh(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 44,
                color: theme.colorScheme.secondary,
              ),
              const SizedBox(height: 12),
              Text(
                'Chưa có tin nhắn nào',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Bấm nút tạo mới để bắt đầu trò chuyện.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      }
      return const AppEmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Chưa có tin nhắn',
        message:
            'Hãy bắt đầu trò chuyện với bạn bè để cùng ôn luyện ngân hàng đề.',
      );
    }

    return SqbRefresh(
      onRefresh: controller.refresh,
      child: ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length + (controller.hasNext ? 1 : 0),
        separatorBuilder: (_, _) =>
            const Divider(indent: 78, endIndent: 16, height: 1),
        itemBuilder: (context, index) {
          if (index == items.length) {
            return Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: TextButton(
                  onPressed: controller.isLoadingMore
                      ? null
                      : controller.loadMore,
                  child: Text(
                    controller.isLoadingMore
                        ? 'Đang tải…'
                        : 'Tải thêm hội thoại',
                  ),
                ),
              ),
            );
          }

          final item = items[index];
          final theme = Theme.of(context);
          final hasUnread = item.unreadCount > 0;
          final time = item.updatedAt?.toLocal();
          final stamp = time == null
              ? null
              : DateUtils.isSameDay(time, DateTime.now())
              ? "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}"
              : "${time.day}/${time.month}";

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 5,
            ),
            leading: AppAvatar(
              imageUrl: item.displayAvatarUrl,
              name: item.displayName,
              size: 46,
            ),
            title: Text(
              item.displayName,
              style: TextStyle(
                fontWeight: hasUnread ? FontWeight.bold : FontWeight.w600,
              ),
            ),
            subtitle: Text(
              item.lastMessageContent ?? 'Bắt đầu cuộc trò chuyện',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: hasUnread
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            trailing: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (stamp != null)
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(stamp, style: theme.textTheme.bodySmall),
                    ),
                  ),
                if (hasUnread)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Semantics(
                      label: 'Có tin nhắn chưa đọc',
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            onTap: () => _navigateToConversation(item),
          );
        },
      ),
    );
  }
}
