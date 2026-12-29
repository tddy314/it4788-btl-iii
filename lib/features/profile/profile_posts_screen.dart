import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_states.dart';
import '../posts/paged_controller.dart';
import '../posts/post_card.dart';
import '../posts/post_detail_screen.dart';
import '../posts/post_models.dart';
import '../posts/posts_repository.dart';
import '../relationships/social_repository.dart';
import '../relationships/social_state.dart';

/// The same post cards and detail flow as the feed, scoped to one profile.
class ProfilePostsScreen extends StatefulWidget {
  const ProfilePostsScreen({
    super.key,
    required this.userId,
    required this.changes,
    this.header,
    this.refreshHeader,
  });
  final String userId;
  final SocialChanges changes;
  final Widget? header;
  final Future<void> Function()? refreshHeader;
  @override
  State<ProfilePostsScreen> createState() => _ProfilePostsScreenState();
}

class _ProfilePostsScreenState extends State<ProfilePostsScreen> {
  PagedController<Post>? _list;
  late SocialRepository _social;
  late PostsRepository _posts;
  int _revision = 0;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list != null) return;
    final d = AppScope.of(context);
    _social = SocialRepository(api: d.api, lease: widget.changes.lease());
    _posts = PostsRepository(d.api);
    _revision = widget.changes.revision;
    _list = PagedController<Post>(
      session: d.session,
      id: (p) => p.id,
      fetch: (after, cancel) async {
        bool? friend;
        if (widget.userId != _social.lease.userId) {
          final relation = await _social.stats(widget.userId);
          friend = relation.isFriend;
          if (relation.blocked != false) {
            throw const AppFailure(
              FailureKind.forbidden,
              'Không thể xem bài viết.',
            );
          }
        }
        final page = await _social.read(
          'users/${widget.userId}/posts',
          (data) => CursorPage.fromJson(data, Post.fromJson),
          query: {'limit': 20, 'after': ?after},
        );
        // Never mix another author's posts into this profile.
        return CursorPage<Post>(
          page.items
              .where(
                (p) =>
                    p.author.id?.toString() == widget.userId &&
                    p.visibleTo(_social.lease.userId) &&
                    (p.visibility != 'FRIENDS' ||
                        widget.userId == _social.lease.userId ||
                        friend == true),
              )
              .toList(),
          page.after,
          page.hasNext,
        );
      },
      cache: d.cache,
      resource: 'profile/${widget.userId}/posts-v1',
      encode: (p) => p.toJson(),
      decode: Post.fromJson,
      cacheable: (p) =>
          p.visibility == 'PUBLIC' && p.author.id?.toString() == widget.userId,
    );
    _list!.addListener(_changed);
    widget.changes.addListener(_socialChanged);
    unawaited(_list!.start());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _scrolled() {
    final list = _list;
    if (list != null &&
        list.failure == null &&
        _scroll.position.extentAfter < 300) {
      unawaited(list.more());
    }
  }

  void _socialChanged() {
    if (_revision == widget.changes.revision) return;
    _revision = widget.changes.revision;
    if (widget.changes.lastBlockedUserId == widget.userId &&
        widget.changes.lastMutationConfirmed) {
      unawaited(
        _list?.invalidate(
          const AppFailure(FailureKind.forbidden, 'Không thể xem bài viết.'),
        ),
      );
    } else {
      unawaited(_list?.refresh());
    }
  }

  void _update(Post post) =>
      _list?.replaceWhere((p) => p.id == post.id, (_) => post);
  void _remove(int id) => _list?.removeWhere((p) => p.id == id);
  void _open(Post post, {String? action}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PostDetailScreen(
        id: post.id,
        initial: post,
        initialAction: action,
        onChanged: _update,
        onUnavailable: () => _remove(post.id),
      ),
    ),
  );

  @override
  void dispose() {
    widget.changes.removeListener(_socialChanged);
    if (_list != null) {
      _social.dispose();
      _list!.removeListener(_changed);
      _list!.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: widget.header != null
          ? null
          : AppBar(
              title: Text(
                widget.userId == widget.changes.userId
                    ? 'Bài viết của tôi'
                    : 'Bài viết',
              ),
            ),
      body: list == null
          ? const AppLoadingState()
          : SqbRefresh(
              onRefresh: () async {
                await Future.wait<void>([
                  list.refresh(),
                  if (widget.refreshHeader != null) widget.refreshHeader!(),
                ]);
              },
              child: ListView.builder(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: list.items.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      children: [
                        if (widget.header != null) widget.header!,
                        if (list.busy) const AppLoadingLine(),
                        if (list.failure != null)
                          AppErrorState(
                            message: list.failure!.message,
                            onRetry: list.refresh,
                          ),
                        if (list.initialized &&
                            !list.busy &&
                            list.failure == null &&
                            list.items.isEmpty)
                          const AppEmptyState(title: 'Chưa có bài viết'),
                      ],
                    );
                  }
                  if (index > list.items.length) {
                    return list.hasNext
                        ? TextButton(
                            onPressed: list.busy ? null : list.more,
                            child: const Text('Tải thêm'),
                          )
                        : const SizedBox(height: 16);
                  }
                  final post = list.items[index - 1];
                  return PostCard(
                    key: ValueKey(post.id),
                    post: post,
                    repository: _posts,
                    onChanged: _update,
                    onUnavailable: () => _remove(post.id),
                    onOpen: () => _open(post),
                    onAction: (action) => _open(post, action: action),
                  );
                },
              ),
            ),
    );
  }
}
