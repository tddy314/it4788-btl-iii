import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/notifications/controllers/supplemental_notifications.dart';
import 'package:it4788_btl/features/notifications/data/academic_notification_source.dart';
import 'package:it4788_btl/features/notifications/models/notification_item.dart';

import '../question_bank/qb_fakes.dart';
import '../posts/posts_test.dart' show postJson, pageJson;

Map<String, Object?> comment(
  int id, {
  int author = 8,
  int? parent,
  bool deleted = false,
}) => {
  'comment_id': id,
  'content': 'Bình luận $id',
  'author': {'user_id': author, 'full_name': 'Bạn học'},
  'parent_comment_id': parent,
  'deleted': deleted,
  'created_at': '2026-12-08T03:00:00Z',
};

void main() {
  test(
    'Merged feed sorts, caps at 100 and prefers an exact matching server event',
    () {
      final time = DateTime.utc(2026, 12, 8);
      final server = NotificationItem(
        notificationId: '1',
        type: 'NEW_COMMENT',
        title: '',
        body: 'Server',
        createdAt: time,
        actor: const NotificationActor(userId: '8', fullName: 'Bạn'),
        target: const NotificationTarget(type: 'POST', id: '10'),
      );
      final supplement = NotificationItem(
        notificationId: 'own-post-comment:201',
        type: 'NEW_COMMENT',
        title: '',
        body: 'Local',
        createdAt: time,
        actor: server.actor,
        target: server.target,
        isSupplemental: true,
      );
      final merged = mergeNotificationFeeds(
        [server],
        [
          supplement,
          for (var i = 0; i < 130; i++)
            NotificationItem(
              notificationId: 'friend:$i',
              type: 'FRIEND_REQUEST',
              title: '',
              body: '',
              createdAt: time.subtract(Duration(minutes: i + 1)),
              isSupplemental: true,
            ),
        ],
      );
      expect(merged.length, 100);
      expect(merged.first.notificationId, '1');
      expect(
        merged.where((n) => n.notificationId == supplement.notificationId),
        isEmpty,
      );
      expect(merged.skip(1).every((n) => n.isRead), isTrue);
    },
  );
  late QbHarness h;
  setUp(() async {
    h = QbHarness();
    await h.signIn();
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'STUDENT'});
    h.adapter.json('GET', 'sessions/my-submissions', page([]));
    h.adapter.json('GET', 'posts/me', pageJson([]));
    h.adapter.json('GET', 'friendships/requests/received', pageJson([]));
  });
  tearDown(() => h.dependencies.dispose());

  test('Pending friend requests and other authors direct comments become read-only notices', () async {
    h.adapter.json(
      'GET',
      'posts/me',
      pageJson([
        {...postJson(), 'comment_count': 5},
        {
          ...postJson(11),
          'author': {'user_id': 8, 'full_name': 'Other'},
          'comment_count': 1,
        },
      ]),
    );
    h.adapter.json(
      'GET',
      'comments',
      pageJson([
        comment(201),
        comment(202, author: 7),
        comment(203, deleted: true),
        comment(204, parent: 201),
      ]),
    );
    h.adapter.json(
      'GET',
      'friendships/requests/received',
      pageJson([
        {
          'requester': {'user_id': 9, 'full_name': 'Bạn mới'},
          'status': 'PENDING',
          'created_at': '2026-12-08T04:00:00Z',
        },
      ]),
    );
    final source = SupplementalNotifications(api: h.api, store: h.drafts);
    await source.initialize();
    expect(source.error, isNull);
    expect(source.items.map((n) => n.type), ['FRIEND_REQUEST', 'NEW_COMMENT']);
    expect(source.items.every((n) => n.isRead && n.isSupplemental), isTrue);
    expect(source.items.last.target?.id, '10');
    expect(
      h.adapter.called('GET', 'comments').single.queryParameters['target_id'],
      10,
    );
    expect(h.adapter.requests.every((r) => r.method == 'GET'), isTrue);
    source.dispose();
    h.connection.change(ConnectionStatus.offline);
    final offline = SupplementalNotifications(api: h.api, store: h.drafts);
    await offline.initialize();
    expect(offline.items.length, 2);
    expect(offline.error, isNotNull);
    offline.dispose();
  });

  test('Friend pagination sends the composite cursor unchanged and refresh removes handled requests', () async {
    final seen = <String?>[];
    h.adapter.on('GET', 'friendships/requests/received', (r) async {
      seen.add(r.queryParameters['cursor'] as String?);
      final next = seen.length == 1;
      return envelope({
        'items': [
          {
            'requester': {'user_id': next ? 8 : 9, 'full_name': 'Bạn'},
            'status': 'PENDING',
            'created_at': '2026-12-08T04:00:00Z',
          },
        ],
        'pagination': {'after': 1234, 'has_next': next},
        'next_cursor': next ? '2026-12-08T04:00:00Z|8' : null,
      });
    });
    final source = SupplementalNotifications(api: h.api, store: h.drafts);
    await source.initialize();
    expect(seen, [null, '2026-12-08T04:00:00Z|8']);
    expect(source.items.length, 2);
    h.adapter.json('GET', 'friendships/requests/received', pageJson([]));
    await source.refresh();
    expect(source.items, isEmpty);
    source.dispose();
  });

  test('Comment source follows separate post/comment cursors and removes deleted notices', () async {
    h.adapter.on(
      'GET',
      'posts/me',
      (r) async => envelope(
        pageJson(
          [
            {
              ...postJson(r.queryParameters['after'] == null ? 10 : 9),
              'comment_count': 2,
            },
          ],
          after: r.queryParameters['after'] == null ? 10 : null,
          next: r.queryParameters['after'] == null,
        ),
      ),
    );
    h.adapter.on('GET', 'comments', (r) async {
      expect(r.queryParameters['parent_comment_id'], isNull);
      final first = r.queryParameters['after'] == null;
      final post = r.queryParameters['target_id'] as int;
      return envelope(
        pageJson(
          [comment(post * 100 + (first ? 1 : 2))],
          after: first ? post * 100 + 1 : null,
          next: first,
        ),
      );
    });
    final source = SupplementalNotifications(api: h.api, store: h.drafts);
    await source.initialize();
    expect(source.error, isNull);
    expect(source.items.length, 4);
    h.adapter.json('GET', 'comments', pageJson([comment(1001, deleted: true)]));
    await source.refresh();
    expect(source.items, isEmpty);
    source.dispose();
  });

  test('Account switch discards late comment responses and performs no cross-account cache write', () async {
    h.adapter.json(
      'GET',
      'posts/me',
      pageJson([
        {...postJson(), 'comment_count': 1},
      ]),
    );
    final pending = Completer<ResponseBody>();
    h.adapter.on('GET', 'comments', (_) => pending.future);
    final source = SupplementalNotifications(api: h.api, store: h.drafts);
    final work = source.initialize();
    while (h.adapter.called('GET', 'comments').isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    await h.signIn('9');
    pending.complete(envelope(pageJson([comment(201)])));
    await work;
    expect(source.items, isEmpty);
    expect(
      await h.drafts.read(userId: '9', name: 'notifications.supplemental.v1'),
      isNull,
    );
    source.dispose();
  });

  test('Student results include partial and all-rejected outcomes, only after RESOLVED', () async {
    h.adapter.json(
      'GET',
      'sessions/my-submissions',
      page([
        summaryJson(40, status: 'RESOLVED'),
        summaryJson(41, status: 'RESOLVED'),
        summaryJson(42, status: 'REVIEWING'),
      ]),
    );
    for (final id in [40, 41]) {
      final detail = detailJson(id, status: 'RESOLVED');
      detail['reviewed_at'] = '2026-12-08T05:00:00Z';
      for (final q in detail['questions'] as List) {
        (q as Map)['status'] = id == 40 ? 'APPROVED' : 'REJECTED';
      }
      if (id == 40) {
        ((detail['questions'] as List).first as Map)['status'] = 'REJECTED';
      }
      h.adapter.json('GET', 'sessions/my-submissions/$id', detail);
    }
    final results = await academicNotices(h.api, '7');
    expect(results.length, 2);
    expect(
      results.firstWhere((n) => n.target?.id == '40').body,
      contains('2 câu được chọn, 1 câu không được chọn'),
    );
    expect(
      results.firstWhere((n) => n.target?.id == '41').body,
      contains('0 câu được chọn'),
    );
    expect(h.adapter.called('GET', 'sessions/my-submissions/42'), isEmpty);
    expect(
      results.every((n) => n.isRead && n.target?.type == 'SESSION'),
      isTrue,
    );
    expect(
      h.adapter.requests.any((r) => r.path.contains('lecturer/')),
      isFalse,
    );
  });

  test('Lecturer notices are restricted to assigned classes and pending/reviewing sessions', () async {
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
    h.adapter.json('GET', 'lecturer/course-classes/my-classes', [
      {'course_class_id': 100},
    ]);
    h.adapter.json(
      'GET',
      'lecturer/sessions/reviewable',
      pageJson([
        for (final (id, classId, status) in [
          (40, 100, 'PENDING'),
          (41, 999, 'PENDING'),
          (42, 100, 'RESOLVED'),
          (43, 100, 'REVIEWING'),
        ])
          {
            'session_id': id,
            'course_class_id': classId,
            'status': status,
            'title': 'Đề xuất $id',
            'created_at': '2026-12-08T05:00:00Z',
          },
      ]),
    );
    final results = await academicNotices(h.api, '7');
    expect(results.map((n) => n.target?.id), ['40', '43']);
    expect(
      results.every(
        (n) => n.target?.type == 'LECTURER_SESSION' && n.actor == null,
      ),
      isTrue,
    );
    expect(h.adapter.called('GET', 'sessions/my-submissions'), isEmpty);
  });
}
