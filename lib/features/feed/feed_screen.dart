import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

import '../../app/reconnect.dart';
import '../games/games_screen.dart';

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../app/theme/feed_background.dart';
import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/app_glass_surface.dart';
import '../../core/widgets/app_states.dart';
import '../posts/paged_controller.dart';
import '../posts/post_author_link.dart';
import '../posts/post_card.dart';
import '../posts/post_composer_sheet.dart';
import '../posts/post_composer_screen.dart';
import '../posts/post_detail_screen.dart';
import '../posts/post_models.dart';
import '../posts/posts_list_screen.dart';
import '../posts/posts_repository.dart';
import '../posts/picker_recovery.dart';
import 'feed_repository.dart';
import '../relationships/social_scope.dart';
import '../relationships/social_repository.dart';
import '../relationships/block_monitor.dart';
import '../relationships/social_state.dart';
import '../search/post_search_screen.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});
  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen>
    with WidgetsBindingObserver, Reconnect<FeedScreen> {
  @override
  void onReconnect() {
    _refresh();
    _avatar();
  }

  PagedController<FeedItem>? _controller;
  String? _avatarUrl;
  Future<void> _avatar() async {
    final deps = AppScope.of(context);
    final id = deps.session.tokens?.userId;
    try {
      final url = await deps.api.get(
        'users/me',
        decode: (data) => data is Map && data['user_id'].toString() == id
            ? data['avatar_url'] as String?
            : null,
      );
      if (mounted && deps.session.tokens?.userId == id) {
        setState(() => _avatarUrl = url);
      }
    } catch (_) {}
  }

  late FeedRepository _feed;
  late PostsRepository _posts;
  final _scroll = ScrollController();
  final _countCancel = CancelToken();
  bool _counting = false;
  int _newCount = 0;
  String? _countError;
  DateTime _since = DateTime.now();
  SocialChanges? _social;
  int _socialRevision = 0;
  SocialRepository? _blockRepo;
  Timer? _blockTimer;
  int _nextAuthor = 0;
  bool _refreshPending = false;
  Set<String> _blocked = {};

  void _pollAuthor() {
    final repo = _blockRepo;
    final feed = _controller;
    if (repo == null || feed == null || !feed.active) return;
    final ids = <String>{
      ..._blocked,
      for (final item in feed.items) ...[
        if (item.actor.id != null) item.actor.id.toString(),
        if (item.post?.author.id != null) item.post!.author.id.toString(),
      ],
    }..remove(repo.lease.userId);
    if (ids.isNotEmpty) {
      unawaited(repo.checkBlock(ids.elementAt(_nextAuthor++ % ids.length)));
    }
  }

  bool _visible(FeedItem e) =>
      !_blocked.contains(e.actor.id.toString()) &&
      !_blocked.contains(e.post?.author.id.toString());
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_scrolled);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final social = SocialScope.maybeOf(context);
    if (_social != social) {
      _social?.removeListener(_socialChanged);
      _blockTimer?.cancel();
      _blockRepo?.dispose();
      _social = social;
      _blocked = social?.blockedIds ?? {};
      if (social?.userId != null) {
        _blockRepo = SocialRepository(
          api: AppScope.of(context).api,
          lease: social!.lease(),
        );
        _blockTimer = monitorBlocks(context, _pollAuthor);
      }
      _socialRevision = social?.revision ?? 0;
      _social?.addListener(_socialChanged);
    }
    if (_controller != null) return;
    final d = AppScope.of(context);
    _avatar();
    _feed = FeedRepository(d.api, onPostUnavailable: _remove);
    _posts = PostsRepository(d.api);
    _controller = PagedController(
      session: d.session,
      fetch: _feed.fetch,
      id: (FeedItem e) => e.id,
      cache: d.cache,
      resource: 'feed/home-v1',
      encode: (e) => e.toJson(),
      decode: FeedItem.fromJson,
      cacheable: (e) =>
          _visible(e) && (e.post == null || e.post!.visibility == 'PUBLIC'),
    );
    _controller!.addListener(_changed);
    unawaited(_controller!.start());
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverPicker());
  }

  void _socialChanged() {
    final social = _social;
    if (!mounted ||
        social == null ||
        social.busy ||
        _socialRevision == social.revision) {
      return;
    }
    _socialRevision = social.revision;
    _blocked = social.blockedIds;
    _refreshPending = _controller?.busy == true;
    setState(() {});
    unawaited(_controller?.persist());
    unawaited(_controller?.refresh());
  }

  Future<void> _recoverPicker() async {
    if (!mounted || _controller?.active != true) return;
    try {
      final recovery = PickerRecovery(AppScope.of(context).drafts);
      final pending = await recovery.pending(_controller!.userId);
      if (!mounted || !_controller!.active || pending == null) return;
      final original = pending['original'] == null
          ? null
          : Post.fromJson(pending['original']);
      await Navigator.of(context).push<int>(
        MaterialPageRoute(
          settings: const RouteSettings(name: "/recovered-compose"),
          builder: (_) => PostComposerScreen(original: original),
        ),
      );
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted) {
        setState(
          () => _countError =
              'Không khôi phục được bộ chọn ảnh. Bản nháp vẫn có thể mở lại.',
        );
      }
    }
  }

  void _changed() {
    if (_refreshPending && _controller?.busy == false) {
      _refreshPending = false;
      unawaited(_controller?.refresh());
    }
    if (mounted) setState(() {});
  }

  void _scrolled() {
    final c = _controller;
    if (c != null && c.failure == null && _scroll.position.extentAfter < 300) {
      unawaited(c.more());
    }
  }

  Future<void> _refresh() async {
    final began = DateTime.now();
    await _controller!.refresh();
    if (mounted && _controller!.failure == null) {
      setState(() {
        _newCount = 0;
        _since = began;
        _countError = null;
      });
    }
  }

  Future<void> _checkNew({bool manual = false}) async {
    if (_counting || _controller?.active != true || _controller!.busy) return;
    setState(() {
      _counting = true;
      _countError = null;
    });
    try {
      final value = await _feed.newCount(_since, _countCancel);
      if (mounted && _controller!.active) {
        setState(() => _newCount = value);
        if (manual && value == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Chưa có hoạt động mới.')),
          );
        }
      }
    } on AppFailure catch (e) {
      if (mounted) setState(() => _countError = e.message);
      if (accessRevoked(e)) await _controller!.refresh();
    } finally {
      if (mounted) setState(() => _counting = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_checkNew());
  }

  void _update(Post p) => _controller?.replaceWhere(
    (e) => e.post?.id == p.id,
    (e) => e.withPost(p),
  );
  void _remove(int id) => _controller?.removeWhere((e) => e.post?.id == id);
  void _open(Post p, {String? action}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PostDetailScreen(
        id: p.id,
        initial: p,
        initialAction: action,
        onChanged: _update,
        onUnavailable: () => _remove(p.id),
      ),
    ),
  );
  Future<void> _compose() async {
    final id = await showPostComposer(context);
    if (id == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã lưu bài viết.')));
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PostDetailScreen(
          id: id,
          onChanged: _update,
          onUnavailable: () => _remove(id),
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  void dispose() {
    _blockTimer?.cancel();
    _blockRepo?.dispose();
    _social?.removeListener(_socialChanged);
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _countCancel.cancel();
    _controller?.removeListener(_changed);
    _controller?.dispose();
    super.dispose();
  }

  Widget _header(BuildContext context, FeedBackgroundController background) {
    return ListenableBuilder(
      listenable: background,
      builder: (context, _) {
        final photo = background.enabled;
        final foreground = photo
            ? Colors.white
            : Theme.of(context).colorScheme.onSurface;
        return Stack(
          children: [
            FeedBanner(background),
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                8 + MediaQuery.paddingOf(context).top,
                12,
                8,
              ),
              child: IconButtonTheme(
                data: IconButtonThemeData(
                  style: IconButton.styleFrom(foregroundColor: foreground),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'SQB',
                            style: TextStyle(
                              fontSize: 28,
                              height: 1.1,
                              color: foreground,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              letterSpacing: -1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    AppGlassSurface(
                      overPhoto: photo,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Tìm bài viết',
                            icon: const Icon(Icons.search_rounded, size: 23),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const PostSearchScreen(),
                              ),
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Tùy chọn bảng tin',
                            icon: const Icon(Icons.tune_rounded, size: 21),
                            onSelected: (value) {
                              if (value == 'new') {
                                _checkNew(manual: true);
                                return;
                              }
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PostsListScreen(
                                    videos: value == 'videos',
                                    onChanged: _update,
                                    onUnavailable: _remove,
                                  ),
                                ),
                              );
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'mine',
                                child: Text('Bài của tôi'),
                              ),
                              PopupMenuItem(
                                value: 'videos',
                                child: Text('Video bài giảng'),
                              ),
                              PopupMenuItem(
                                value: 'new',
                                child: Text('Kiểm tra tin mới'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppGlassSurface(
                      overPhoto: photo,
                      child: IconButton(
                        tooltip: 'Trò chơi',
                        onPressed: () => openGames(context),
                        icon: Image.asset(
                          'assets/games/streak.png',
                          width: 28,
                          height: 28,
                          cacheWidth: 90,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppGlassSurface(
                      overPhoto: photo,
                      child: IconButton(
                        tooltip: 'Đoạn chat',
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 22,
                        ),
                        onPressed: () =>
                            Navigator.of(context).pushNamed('/conversations'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c == null) return const AppLoadingState();
    final items = c.items.where(_visible).toList();
    return SqbRefresh(
      onRefresh: _refresh,
      child: ListView.builder(
        key: const PageStorageKey('home-feed'),
        padding: EdgeInsets.only(
          bottom: 20 + MediaQuery.paddingOf(context).bottom,
        ),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              children: [
                _header(
                  context,
                  AppScope.of(context).appearance.backgroundFor(c.userId),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: _compose,
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    AppAvatar(
                                      imageUrl: _avatarUrl,
                                      name: '',
                                      size: 36,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: AppGlassSurface(
                                        corner: 14,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 13,
                                            vertical: 11,
                                          ),
                                          child: Text(
                                            'Bạn muốn chia sẻ điều gì?',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_newCount > 0)
                        Center(
                          child: FilledButton.icon(
                            onPressed: _refresh,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              textStyle: Theme.of(context)
                                  .textTheme
                                  .labelMedium,
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(
                              Icons.arrow_upward_rounded,
                              size: 16,
                            ),
                            label: Text('Có $_newCount hoạt động mới'),
                          ),
                        ),
                      if (_countError != null) Text(_countError!),
                      if (c.cached && c.savedAt != null)
                        Text('Đang xem bản lưu lúc ${postTime(c.savedAt)}'),
                      if (c.storageWarning != null) Text(c.storageWarning!),
                      if (c.failure != null)
                        if (items.isEmpty)
                          AppErrorState(
                            message: c.failure!.message,
                            onRetry: _refresh,
                          )
                        else
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.failure!.message),
                              TextButton(
                                onPressed: _refresh,
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                      if (c.busy) const AppLoadingLine(),
                      const Divider(height: 1),
                    ],
                  ),
                ),
              ],
            );
          }
          if (index == items.length + 1) {
            if (!c.initialized) return const AppLoadingState();
            if (c.failure != null || c.cached) {
              return const SizedBox(height: 24);
            }
            if (items.isEmpty && !c.busy && !c.hasNext && c.failure == null) {
              return const AppEmptyState(
                title: 'Bảng tin chưa có hoạt động',
                message: 'Bạn có thể tạo bài viết đầu tiên hoặc quay lại sau.',
              );
            }
            if (c.hasNext) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: TextButton(
                  onPressed: c.busy ? null : c.more,
                  child: const Text('Tải thêm'),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                items.isEmpty
                    ? ''
                    : c.items.length >= 200
                    ? 'Đã tải 200 hoạt động. Kéo xuống để làm mới.'
                    : 'Bạn đã xem hết bảng tin.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            );
          }
          final item = items[index - 1];
          if (item.post != null) {
            return PostCard(
              key: ValueKey('post-${item.id}'),
              post: item.post!,
              repository: _posts,
              onChanged: _update,
              onUnavailable: () => _remove(item.post!.id),
              onOpen: () => _open(item.post!),
              onAction: (action) => _open(item.post!, action: action),
            );
          }
          final title = item.title.isNotEmpty
              ? item.title
              : switch (item.action) {
                  'SESSION_RESOLVED_APPROVED' =>
                    'Bộ câu hỏi có câu đã được chấp nhận',
                  'EARNED_BADGE' => 'Vừa nhận huy hiệu',
                  'REACHED_MILESTONE' => 'Vừa đạt cột mốc học tập',
                  _ => 'Hoạt động học tập mới',
                };
          return Card(
            key: ValueKey(item.id),
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PostAuthorLink(
                    author: item.actor,
                    child: AppAvatar(
                      name: item.actor.name,
                      imageUrl: item.actor.avatar,
                      size: 36,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.actor.name,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          postTime(item.createdAt),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
