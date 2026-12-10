import '../../../core/widgets/app_filter_chip.dart';

import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/widgets/app_states.dart';
import '../controllers/notification_controller.dart';
import '../controllers/notification_session.dart';
import '../controllers/supplemental_notifications.dart';
import '../models/notification_item.dart';
import '../data/notification_repository.dart';
import 'widgets/notification_deep_link_handler.dart';
import 'widgets/notification_tile.dart';

enum NotificationFilter { all, unread, academic }

class NotificationsTab extends StatefulWidget {
  const NotificationsTab({super.key});

  @override
  State<NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<NotificationsTab> {
  NotificationController? _controller;
  final _scrollController = ScrollController();
  NotificationFilter _selectedFilter = NotificationFilter.all;
  bool _initialized = false;
  bool _ownsController = false;
  bool _visible = false;
  SupplementalNotifications? _supplemental;
  int _displayLimit = 20;
  bool _loadingMore = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final becameVisible = visible && !_visible;
    _visible = visible;
    final sharedSession = NotificationSessionScope.maybeOf(context);
    if (!_initialized) {
      _initialized = true;
      final deps = AppScope.of(context);
      final userId = deps.session.tokens?.userId ?? 'anonymous';
      if (deps.session.tokens != null) {
        _supplemental = SupplementalNotifications(
          api: deps.api,
          store: deps.drafts,
        )..initialize();
      }
      final shared = sharedSession?.controller;
      if (shared != null) {
        _controller = shared;
      } else {
        _ownsController = true;
        final repository = NotificationRepository(
          api: deps.api,
          cache: deps.cache,
          privateStore: deps.drafts,
        );
        _controller = NotificationController(
          repository: repository,
          userId: userId,
          isCurrent: () => mounted && deps.session.tokens?.userId == userId,
        )..initialize();
      }

      _scrollController.addListener(_onScroll);
    }
    if (becameVisible && sharedSession != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _visible) {
          sharedSession.refresh();
          // Initialization already reads the sources for the first tab visit.
          if (_supplemental?.busy == false) _supplemental?.refresh();
        }
      });
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    if (_ownsController) _controller?.dispose();
    _supplemental?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return const AppLoadingState(message: 'Đang tải…');
    }

    return ListenableBuilder(
      listenable: Listenable.merge([controller, ?_supplemental]),
      builder: (context, _) {
        final unread = controller.unreadCount;
        final title = unread > 0 ? 'Thông báo ($unread)' : 'Thông báo';

        return Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              if (unread > 0)
                IconButton(
                  tooltip: 'Đánh dấu tất cả là đã đọc',
                  icon: const Icon(Icons.done_all_rounded),
                  onPressed: controller.isMarkingAllRead
                      ? null
                      : () => controller.markAllAsRead(),
                ),
              IconButton(
                tooltip: 'Đoạn chat',
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                onPressed: () {
                  Navigator.of(context).pushNamed('/conversations');
                },
              ),
              IconButton(
                tooltip: 'Cài đặt thông báo',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () {
                  Navigator.of(context).pushNamed('/settings/push');
                },
              ),
            ],
          ),
          body: Column(
            children: [
              // Thanh lọc danh mục thông báo
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    AppFilterChip(
                      label: const Text('Tất cả'),
                      selected: _selectedFilter == NotificationFilter.all,
                      onSelected: (_) => setState(
                        () => _selectedFilter = NotificationFilter.all,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppFilterChip(
                      label: Text(
                        unread > 0 ? 'Chưa đọc ($unread)' : 'Chưa đọc',
                      ),
                      selected: _selectedFilter == NotificationFilter.unread,
                      onSelected: (_) => setState(
                        () => _selectedFilter = NotificationFilter.unread,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppFilterChip(
                      avatar: const Icon(Icons.school_outlined, size: 16),
                      label: const Text('Ngân hàng đề'),
                      selected: _selectedFilter == NotificationFilter.academic,
                      onSelected: (_) => setState(
                        () => _selectedFilter = NotificationFilter.academic,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (controller.errorMessage != null && _mergedItems.isNotEmpty)
                MaterialBanner(
                  content: Text(controller.errorMessage!),
                  actions: [
                    TextButton(
                      onPressed: controller.isLoading ? null : _refresh,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              if (_supplemental?.error != null)
                MaterialBanner(
                  content: Text(_supplemental!.error!),
                  actions: [
                    TextButton(
                      onPressed: _supplemental!.busy ? null : _refresh,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),

              // Danh sách thông báo
              Expanded(child: _buildBody(context, controller)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, NotificationController controller) {
    final merged = _mergedItems;
    if ((controller.isLoading || _supplemental?.busy == true) &&
        merged.isEmpty) {
      return const AppLoadingState(message: 'Đang tải…');
    }

    if (controller.errorMessage != null && merged.isEmpty) {
      return AppErrorState(
        message: controller.errorMessage!,
        onRetry: _refresh,
      );
    }

    var displayItems = merged.take(_displayLimit).toList();
    if (_selectedFilter == NotificationFilter.unread) {
      displayItems = displayItems.where((e) => !e.isRead).toList();
    } else if (_selectedFilter == NotificationFilter.academic) {
      displayItems = displayItems.where((e) {
        final t = e.type.toUpperCase();
        return t.contains('SESSION') || t.contains('QUESTION');
      }).toList();
    }

    if (displayItems.isEmpty) {
      final emptyMsg = switch (_selectedFilter) {
        NotificationFilter.unread => 'Không có thông báo chưa đọc nào.',
        NotificationFilter.academic =>
          'Chưa có thông báo liên quan đến ngân hàng câu hỏi.',
        NotificationFilter.all => 'Bạn sẽ nhận được thông báo khi có bạn bè tương tác hoặc kết quả duyệt câu hỏi.',
      };
      return RefreshIndicator.noSpinner(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 300,
              child: AppEmptyState(
                icon: Icons.notifications_none_outlined,
                title: 'Chưa có thông báo',
                message: emptyMsg,
              ),
            ),
            if (_hasMore)
              TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'Đang tải…' : 'Tải thêm thông báo'),
              ),
          ],
        ),
      );
    }

    return RefreshIndicator.noSpinner(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: displayItems.length + (_hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 2),
        itemBuilder: (context, index) {
          if (index == displayItems.length) {
            return Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: TextButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: Text(
                    _loadingMore ? 'Đang tải…' : 'Tải thêm thông báo',
                  ),
                ),
              ),
            );
          }

          final item = displayItems[index];
          return NotificationTile(
            key: ValueKey(item.notificationId),
            notification: item,
            onTap: () async {
              if (!item.isSupplemental) {
                controller.markAsRead(item.notificationId);
              }
              await NotificationDeepLinkHandler.handleTap(context, item);
              if (mounted) await _refresh();
            },
          );
        },
      ),
    );
  }

  List<NotificationItem> get _mergedItems {
    return mergeNotificationFeeds(
      _controller?.items ?? <NotificationItem>[],
      _supplemental?.items ?? <NotificationItem>[],
    );
  }

  bool get _hasMore =>
      _displayLimit < 100 &&
      (_mergedItems.length > _displayLimit || _controller?.hasNext == true);

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _displayLimit = 20);
    await Future.wait([
      if (_controller != null) _controller!.refresh(),
      if (_supplemental != null) _supplemental!.refresh(),
    ]);
  }

  Future<void> _loadMore() async {
    if (!mounted || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      if (_controller?.hasNext == true) await _controller!.loadMore();
      if (mounted) {
        setState(() => _displayLimit = (_displayLimit + 20).clamp(20, 100));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }
}
