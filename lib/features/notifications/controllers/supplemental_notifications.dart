import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/draft_store.dart';
import '../../posts/post_models.dart';
import '../models/notification_item.dart';
import '../data/academic_notification_source.dart';

/// Read-only notices derived from direct comments on the signed-in user's posts.
/// No seen/read state, background polling or traversal of reply trees.
class SupplementalNotifications extends ChangeNotifier {
  SupplementalNotifications({required this.api, required this.store})
    : userId = api.session.tokens!.userId {
    api.session.addListener(_sessionChanged);
  }
  final ApiClient api;
  final DraftStore store;
  final String userId;
  static const _name = 'notifications.supplemental.v1';
  List<NotificationItem> items = [];
  bool busy = false, _disposed = false, _invalid = false;
  final _cancel = CancelToken();
  CancelToken? _runCancel;
  bool _timedOut = false;
  CancelToken get _requestCancel => _runCancel ?? _cancel;
  String? error;
  bool get active =>
      !_disposed && !_invalid && api.session.tokens?.userId == userId;
  void _sessionChanged() {
    if (api.session.tokens?.userId != userId) {
      _invalid = true;
      _cancel.cancel();
      _runCancel?.cancel();
    }
  }

  Future<void> initialize() async {
    if (!active || busy) return;
    busy = true;
    try {
      final cache = await store.read(userId: userId, name: _name);
      if (!active) return;
      if (cache?['items'] is List) {
        items = (cache!['items'] as List)
            .map((e) => NotificationItem.fromJson(e as Map<String, dynamic>))
            .where((e) => e.isSupplemental)
            .take(100)
            .toList();
        notifyListeners();
      }
    } catch (_) {
      /* A broken cache cannot prevent a server read. */
    }
    busy = false;
    if (active) await refresh();
  }

  Future<void> refresh() async {
    if (!active || busy) return;
    busy = true;
    error = null;
    _timedOut = false;
    _runCancel = CancelToken();
    final deadline = Timer(const Duration(seconds: 30), () {
      _timedOut = true;
      _runCancel?.cancel();
    });
    notifyListeners();
    try {
      final results = await Future.wait([
        _readSource(_collect, 'own-post-comment:'),
        _readSource(_collectFriends, 'friend:'),
        _readSource(
          () => academicNotices(
            api,
            userId,
            cancel: _requestCancel,
            isCurrent: () => active,
          ),
          'academic:',
        ),
      ]);
      if (!active) return;
      final merged = <String, NotificationItem>{};
      for (final result in results) {
        if (result.failure != null) error = result.failure!.message;
        for (final item in result.items) {
          merged[item.notificationId] = item;
        }
      }
      items =
          (merged.values.toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
              .take(100)
              .toList();
      try {
        await store.save(
          userId: userId,
          name: _name,
          data: {'items': items.take(30).map((e) => e.toJson()).toList()},
        );
      } catch (_) {
        if (active) error = 'Không lưu được thông báo trên máy.';
      }
    } on AppFailure catch (e) {
      if (!active) return;
      error = e.message;
      if (e.kind == FailureKind.forbidden ||
          e.kind == FailureKind.unauthorized) {
        items = [];
        try {
          await store.remove(userId: userId, name: _name);
        } catch (_) {}
      }
    } catch (_) {
      if (active) error = 'Không thể tải bình luận mới. Vui lòng thử lại.';
    } finally {
      deadline.cancel();
      _runCancel = null;
      busy = false;
      if (active) notifyListeners();
    }
  }

  Future<({List<NotificationItem> items, AppFailure? failure})> _readSource(
    Future<List<NotificationItem>> Function() fetch,
    String prefix,
  ) async {
    try {
      final fetched = await fetch();
      if (active) {
        items =
            ([
                  ...items.where((n) => !n.notificationId.startsWith(prefix)),
                  ...fetched,
                ]..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
                .take(100)
                .toList();
        notifyListeners();
      }
      return (items: fetched, failure: null);
    } on AppFailure catch (e) {
      final failure = _timedOut
          ? const AppFailure(
              FailureKind.timeout,
              'Không thể tải đủ thông báo. Vui lòng thử lại.',
            )
          : e;
      final revoked =
          e.kind == FailureKind.forbidden ||
          e.kind == FailureKind.unauthorized ||
          e.kind == FailureKind.notFound;
      return (
        items: revoked
            ? <NotificationItem>[]
            : items.where((n) => n.notificationId.startsWith(prefix)).toList(),
        failure: failure,
      );
    } catch (_) {
      return (
        items: items.where((n) => n.notificationId.startsWith(prefix)).toList(),
        failure: const AppFailure(
          FailureKind.invalidData,
          'Không thể tải đủ thông báo. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<List<NotificationItem>> _collectFriends() async {
    final result = <String, NotificationItem>{};
    final seen = <String>{};
    String? cursor;
    int? after;
    for (var pageIndex = 0; pageIndex < 5; pageIndex++) {
      if (!active) throw AppFailure.unauthorized;
      final data = await api.get(
        'friendships/requests/received',
        cancelToken: _requestCancel,
        query: {
          'limit': 20,
          'cursor': ?cursor,
          if (cursor == null && after != null) 'after': after,
        },
        decode: (v) {
          if (v is! Map<String, dynamic> ||
              v['items'] is! List ||
              v['pagination'] is! Map) {
            throw AppFailure.invalidData;
          }
          return v;
        },
      );
      if (!active) throw AppFailure.unauthorized;
      for (final raw in data['items'] as List) {
        if (raw is! Map<String, dynamic>) throw AppFailure.invalidData;
        if (raw['status'] != 'PENDING') continue;
        final actor = raw['requester'];
        final time = DateTime.tryParse(raw['created_at']?.toString() ?? '');
        if (actor is! Map<String, dynamic> || time == null) continue;
        final id = actor['user_id']?.toString() ?? '';
        if ((int.tryParse(id) ?? 0) <= 0) continue;
        final key = 'friend:$id:${time.toUtc().toIso8601String()}';
        result[key] = NotificationItem(
          notificationId: key,
          type: 'FRIEND_REQUEST',
          title: 'Lời mời kết bạn',
          body: 'đã gửi lời mời kết bạn.',
          createdAt: time,
          isSupplemental: true,
          actor: NotificationActor.fromJson(actor),
          target: NotificationTarget(type: 'USER', id: id),
        );
      }
      final pagination = data['pagination'] as Map;
      if (pagination['has_next'] == false) break;
      if (pagination['has_next'] != true || (data['items'] as List).isEmpty) {
        throw AppFailure.invalidData;
      }
      cursor = data['next_cursor'] as String?;
      after = pagination['after'] as int?;
      final next = cursor ?? after?.toString();
      if (next == null || !seen.add(next)) throw AppFailure.invalidData;
    }
    return result.values.toList();
  }

  Future<List<NotificationItem>> _collect() async {
    var requests = 0;
    Future<CursorPage<T>> read<T>(
      String path,
      T Function(Object?) decode,
      Map<String, dynamic> query,
    ) async {
      if (!active) throw AppFailure.unauthorized;
      // Fail explicitly rather than quietly claiming a partial scan is complete.
      if (++requests > 100) {
        throw const AppFailure(
          FailureKind.rejected,
          'Không thể tải đủ bình luận. Vui lòng thử lại.',
        );
      }
      final page = await api.get(
        path,
        cancelToken: _requestCancel,
        query: query,
        decode: (v) => CursorPage.fromJson(v, decode),
      );
      if (!active) throw AppFailure.unauthorized;
      return page;
    }

    final posts = <int>{};
    final seenPosts = <int>{};
    int? cursor;
    do {
      final page = await read('posts/me', Post.fromJson, {
        'limit': 50,
        'after': ?cursor,
      });
      for (final post in page.items) {
        if (post.author.id?.toString() == userId) {
          posts.add(post.id);
        }
      }
      if (!page.hasNext) break;
      if (page.after == null || !seenPosts.add(page.after!)) {
        throw AppFailure.invalidData;
      }
      cursor = page.after;
    } while (active);

    final notices = <int, NotificationItem>{};
    final jobs = posts.map((id) => _CommentPage(id)).toList();
    // At most four requests at a time. Each post has its own cursor and frontier.
    while (jobs.isNotEmpty) {
      final batch = jobs.take(4).toList();
      jobs.removeRange(0, batch.length);
      final outcomes = await Future.wait(
        batch.map((job) async {
          try {
            final page = await read('comments', PostComment.fromJson, {
              'target_type': 'POST',
              'target_id': job.post,
              'sort': 'newest',
              'limit': 50,
              'after': ?job.after,
            });
            return (job: job, page: page, failure: null as AppFailure?);
          } on AppFailure catch (e) {
            return (
              job: job,
              page: null as CursorPage<PostComment>?,
              failure: e,
            );
          }
        }),
      );
      for (final outcome in outcomes) {
        final job = outcome.job;
        final failure = outcome.failure;
        if (failure != null) {
          if (failure.kind == FailureKind.forbidden ||
              failure.kind == FailureKind.notFound) {
            notices.removeWhere((_, n) => n.target?.id == '${job.post}');
            continue;
          }
          throw failure;
        }
        final page = outcome.page!;
        for (final comment in page.items) {
          if (comment.deleted ||
              comment.parentId != null ||
              comment.createdAt == null ||
              comment.author.id == null ||
              comment.author.id.toString() == userId) {
            continue;
          }
          notices[comment.id] = NotificationItem(
            notificationId: 'own-post-comment:${comment.id}',
            type: 'NEW_COMMENT',
            title: 'Bình luận mới',
            body: 'đã bình luận bài viết của bạn.',
            createdAt: comment.createdAt!,
            isSupplemental: true,
            actor: NotificationActor(
              userId: '${comment.author.id}',
              fullName: comment.author.name,
              avatarUrl: comment.author.avatar,
            ),
            target: NotificationTarget(type: 'POST', id: '${job.post}'),
          );
        }
        final ordered = notices.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        // Keep only a bounded candidate set, without relying on page length as a total.
        if (ordered.length > 100) {
          final keep = ordered.take(100).map((n) => n.notificationId).toSet();
          notices.removeWhere((_, n) => !keep.contains(n.notificationId));
        }
        final oldest = page.items.isEmpty ? null : page.items.last.createdAt;
        final threshold = notices.length == 100
            ? notices.values
                  .map((n) => n.createdAt)
                  .reduce((a, b) => a.isBefore(b) ? a : b)
            : null;
        if (page.hasNext &&
            (threshold == null ||
                oldest == null ||
                !oldest.isBefore(threshold))) {
          if (page.after == null || !job.seen.add(page.after!)) {
            throw AppFailure.invalidData;
          }
          job.after = page.after;
          jobs.add(job);
        }
      }
    }
    return notices.values.toList()..sort((a, b) {
      final time = b.createdAt.compareTo(a.createdAt);
      return time != 0 ? time : a.notificationId.compareTo(b.notificationId);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    api.session.removeListener(_sessionChanged);
    _cancel.cancel();
    _runCancel?.cancel();
    super.dispose();
  }
}

class _CommentPage {
  _CommentPage(this.post);
  final int post;
  int? after;
  final seen = <int>{};
}

List<NotificationItem> mergeNotificationFeeds(
  List<NotificationItem> server,
  List<NotificationItem> supplemental,
) {
  String? event(NotificationItem n) {
    final actor = n.actor?.userId;
    final target = n.target;
    final time = n.createdAt.toUtc().toIso8601String();
    if (['NEW_COMMENT', 'POST_COMMENT', 'COMMENT'].contains(n.type) &&
        actor != null &&
        target?.type == 'POST') {
      return 'comment:$actor:${target!.id}:$time';
    }
    if (target?.type == 'SESSION' &&
        [
          'QUESTION_APPROVED',
          'QUESTION_SESSION',
          'SESSION_APPROVED',
          'SESSION_REJECTED',
        ].contains(n.type)) {
      return 'academic:result:${target!.id}';
    }
    return null;
  }

  // Server notification and pending request timestamps can differ slightly.
  bool matchesRequest(NotificationItem extra) {
    if (extra.type != 'FRIEND_REQUEST' || extra.friendActorId == null) {
      return false;
    }
    return server.any(
      (item) =>
          item.type == 'FRIEND_REQUEST' &&
          item.friendActorId == extra.friendActorId &&
          item.createdAt.difference(extra.createdAt).abs() <=
              const Duration(minutes: 1),
    );
  }

  final serverEvents = {
    for (final n in server)
      if (event(n) != null) event(n)!,
  };
  final combined = <String, NotificationItem>{
    for (final n in server) 'server:${n.notificationId}': n,
    for (final n in supplemental)
      if (!matchesRequest(n) &&
          !serverEvents.contains(n.notificationId) &&
          !serverEvents.contains(event(n)))
        n.notificationId: n,
  };
  return (combined.values.toList()..sort((a, b) {
        final time = b.createdAt.compareTo(a.createdAt);
        return time != 0 ? time : a.notificationId.compareTo(b.notificationId);
      }))
      .take(100)
      .toList();
}
