import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/auth/auth_application.dart';
import 'package:it4788_btl/features/notifications/controllers/notification_session.dart';
import 'package:it4788_btl/features/notifications/data/notification_repository.dart';
import 'package:it4788_btl/features/notifications/models/notification_item.dart';
import 'package:it4788_btl/features/notifications/presentation/notifications_tab.dart';

import '../question_bank/qb_fakes.dart';
import '../lecturer/lecturer_test.dart' show settleReads;
import '../posts/posts_test.dart' show postJson;
import 'supplemental_notifications_test.dart' show comment;

Map<String, Object?> notificationPage(int unread) => {
  'items': [
    {
      'notification_id': 1,
      'type': 'SYSTEM',
      'title': 'Thông báo thử',
      'body': '',
      'created_at': '2026-12-05T03:00:00Z',
      'read_at': unread > 0 ? null : '2026-12-05T04:00:00Z',
    },
  ],
  'unread_count': unread,
  'pagination': {'has_next': false, 'after': null},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QbHarness h;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    h = QbHarness();
    await h.signIn();
    h.adapter.json('GET', 'notifications', notificationPage(1));
    h.adapter.json('GET', 'posts/me', page([], key: 'items'));
    h.adapter.json(
      'GET',
      'friendships/requests/received',
      page([], key: 'items'),
    );
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'STUDENT'});
    h.adapter.json('GET', 'sessions/my-submissions', page([]));
  });
  tearDown(() => h.dependencies.dispose());

  testWidgets('Badge polls after two seconds without opening the tab', (
    tester,
  ) async {
    final session = NotificationSession(h.dependencies);
    try {
      await settleReads(tester);
      expect(session.value, isTrue);
      h.adapter.json('GET', 'notifications', notificationPage(0));
      await tester.pump(const Duration(seconds: 2));
      await settleReads(tester);
      expect(session.value, isFalse);
      session.didChangeAppLifecycleState(AppLifecycleState.paused);
      h.adapter.json('GET', 'notifications', notificationPage(1));
      await tester.pump(const Duration(seconds: 4));
      expect(session.value, isFalse);
      session.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settleReads(tester);
      expect(session.value, isTrue);
    } finally {
      session.dispose();
    }
  });
  final dot = find.byWidgetPredicate((w) => w is Badge && w.isLabelVisible);
  Widget app() => AuthApplication(
    dependencies: h.dependencies,
    tabBuilders: {
      AppTab.feed: (_) => const Text('Bảng tin thử'),
      AppTab.notifications: (_) => const NotificationsTab(),
    },
  );

  testWidgets(
    'Tab combines received requests and comments, while unread filter and dot use server state only',
    (tester) async {
      h.adapter.json(
        'GET',
        'posts/me',
        page([
          {...postJson(), 'comment_count': 1},
        ], key: 'items'),
      );
      h.adapter.json('GET', 'comments', page([comment(201)], key: 'items'));
      h.adapter.json(
        'GET',
        'friendships/requests/received',
        page([
          {
            'requester': {'user_id': 9, 'full_name': 'Bạn mới'},
            'status': 'PENDING',
            'created_at': '2026-12-08T04:00:00Z',
          },
        ], key: 'items'),
      );
      await tester.pumpWidget(app());
      await settleReads(tester);
      // Supplementary source reads happen only when the tab is first opened.
      expect(h.adapter.called('GET', 'comments'), isEmpty);
      await tester.tap(find.byTooltip('Thông báo'));
      await settleReads(tester);
      expect(
        find.textContaining(
          'Bạn học đã bình luận bài viết của bạn.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Bạn mới đã gửi lời mời kết bạn.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Thông báo (1)'), findsOneWidget);
      expect(dot, findsWidgets);
      await tester.tap(find.text('Chưa đọc (1)'));
      await settleReads(tester);
      expect(
        find.textContaining('Bạn học đã bình luận', findRichText: true),
        findsNothing,
      );
      expect(
        find.textContaining('Bạn mới đã gửi', findRichText: true),
        findsNothing,
      );
      expect(find.text('Thông báo thử', findRichText: true), findsOneWidget);
      expect(h.adapter.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'New comment and friend request from API appear on opening notifications without Firebase',
    (tester) async {
      h.adapter.json('GET', 'notifications', {
        'items': [],
        'unread_count': 0,
        'pagination': {'after': null, 'has_next': false},
      });
      await tester.pumpWidget(app());
      await settleReads(tester);
      h.adapter.json('GET', 'notifications', {
        'items': [
          {
            'notification_id': 42,
            'type': 'NEW_COMMENT',
            'title': 'Bình luận mới',
            'body': 'Bạn học đã bình luận bài viết của bạn.',
            'read_at': null,
            'created_at': '2026-12-08T03:00:00Z',
            'target': {'type': 'POST', 'target_id': 10},
          },
          {
            'notification_id': 43,
            'type': 'FRIEND_REQUEST',
            'title': 'Lời mời kết bạn',
            'body': 'Bạn có lời mời kết bạn mới.',
            'read_at': null,
            'created_at': '2026-12-08T03:01:00Z',
            'target': {'type': 'USER', 'target_id': 8},
          },
        ],
        'unread_count': 2,
        'pagination': {'after': null, 'has_next': false},
      });
      await tester.tap(find.byTooltip('Thông báo'));
      await settleReads(tester);
      expect(
        find.text('Bạn học đã bình luận bài viết của bạn.', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Bạn có lời mời kết bạn mới.', findRichText: true),
        findsOneWidget,
      );
      expect(dot, findsWidgets);
      expect(h.adapter.called('GET', 'notifications'), hasLength(2));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Unread dot appears before opening notifications; opening alone keeps it; confirmed read clears it',
    (tester) async {
      await tester.pumpWidget(app());
      await settleReads(tester);
      expect(dot, findsWidgets);
      expect(
        tester.widget<Badge>(dot.first).backgroundColor,
        const Color(0xFFEF3340),
      );
      expect(tester.widget<Badge>(dot.first).label, isNull);
      expect(find.byType(NotificationsTab), findsNothing);
      expect(h.adapter.called('GET', 'notifications'), hasLength(1));

      await tester.tap(find.byTooltip('Thông báo'));
      await settleReads(tester);
      expect(find.text('Thông báo (1)'), findsOneWidget);
      expect(dot, findsWidgets);
      final pending = Completer<ResponseBody>();
      h.adapter.on('POST', 'notifications/read-all', (_) => pending.future);
      await tester.tap(find.byTooltip('Đánh dấu tất cả là đã đọc'));
      await settleReads(tester);
      expect(dot, findsWidgets);
      // Polls after the successful read must reflect the updated server state.
      h.adapter.json('GET', 'notifications', notificationPage(0));
      pending.complete(envelope(null));
      await settleReads(tester);
      expect(dot, findsNothing);
      expect(find.text('Thông báo (1)'), findsNothing);
      await tester.tap(find.byTooltip('Bảng tin'));
      await settleReads(tester);
      expect(dot, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Offline refresh/read failure keeps the same unread dot and notification list',
    (tester) async {
      await tester.pumpWidget(app());
      await settleReads(tester);
      await tester.tap(find.byTooltip('Thông báo'));
      await settleReads(tester);
      h.connection.change(ConnectionStatus.offline);
      await tester.tap(find.byTooltip('Đánh dấu tất cả là đã đọc'));
      await settleReads(tester);
      expect(dot, findsWidgets);
      expect(find.text('Thông báo thử', findRichText: true), findsOneWidget);
      final scope = NotificationSessionScope.maybeOf(
        tester.element(find.byType(NotificationsTab)),
      )!;
      await tester.runAsync(scope.refresh);
      await settleReads(tester);
      expect(dot, findsWidgets);
      expect(h.adapter.called('POST', 'notifications/read-all'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Offline startup restores cached unread count without first visiting the tab',
    (tester) async {
      final repository = NotificationRepository(
        api: h.api,
        cache: h.cache,
        privateStore: h.drafts,
      );
      await repository.saveToCache(
        '7',
        NotificationListResponse.fromJson(notificationPage(3)),
      );
      h.connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(app());
      await settleReads(tester);
      expect(dot, findsWidgets);
      expect(find.byType(NotificationsTab), findsNothing);
      expect(h.adapter.called('GET', 'notifications'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'No unread notifications leaves icon plain and refresh can enable dot',
    (tester) async {
      h.adapter.json('GET', 'notifications', notificationPage(0));
      await tester.pumpWidget(app());
      await settleReads(tester);
      expect(dot, findsNothing);
      final session = NotificationSessionScope.maybeOf(
        tester.element(find.byType(AppShell)),
      )!;
      h.adapter.json('GET', 'notifications', notificationPage(2));
      await tester.runAsync(session.refresh);
      await settleReads(tester);
      expect(dot, findsWidgets);
      expect(
        tester.widget<Badge>(dot.first).backgroundColor,
        const Color(0xFFEF3340),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Account switch discards late response and old dot; no requests when logged out',
    (tester) async {
      final old = Completer<ResponseBody>();
      h.adapter.on('GET', 'notifications', (_) => old.future);
      final session = NotificationSession(h.dependencies);
      await settleReads(tester);
      h.adapter.json('GET', 'notifications', notificationPage(0));
      await tester.runAsync(() => h.signIn('8'));
      await settleReads(tester);
      old.complete(envelope(notificationPage(8)));
      await settleReads(tester);
      expect(session.value, isFalse);
      expect(session.controller!.userId, '8');
      await tester.runAsync(h.session.clear);
      expect(session.value, isFalse);
      expect(session.controller, isNull);
      final requests = h.adapter.requests.length;
      await session.refresh();
      expect(h.adapter.requests, hasLength(requests));
      session.dispose();
    },
  );

  testWidgets(
    'Foreground and reconnect refresh without overlapping requests, pause stops polling',
    (tester) async {
      final session = NotificationSession(h.dependencies);
      await settleReads(tester);
      expect(session.value, isTrue);
      final pending = Completer<ResponseBody>();
      h.adapter.on('GET', 'notifications', (_) => pending.future);
      session.didChangeAppLifecycleState(AppLifecycleState.resumed);
      session.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settleReads(tester);
      expect(h.adapter.called('GET', 'notifications'), hasLength(2));
      h.adapter.json('GET', 'notifications', notificationPage(0));
      pending.complete(envelope(notificationPage(0)));
      await settleReads(tester);
      expect(session.value, isFalse);
      expect(h.adapter.called('GET', 'notifications'), hasLength(3));
      h.adapter.json('GET', 'notifications', notificationPage(1));
      h.connection.change(ConnectionStatus.offline);
      h.connection.change(ConnectionStatus.available);
      await settleReads(tester);
      expect(session.value, isTrue);
      expect(h.adapter.called('GET', 'notifications'), hasLength(4));
      session.didChangeAppLifecycleState(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 5));
      expect(h.adapter.called('GET', 'notifications'), hasLength(4));
      session.dispose();
    },
  );

  testWidgets(
    'Red dot remains visible for selected tab in light and dark themes',
    (tester) async {
      final unread = ValueNotifier(true);
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(theme.brightness),
            theme: theme,
            home: AppShell(hasUnreadNotifications: unread),
          ),
        );
        await tester.pumpAndSettle();
        expect(dot, findsWidgets);
        await tester.tap(find.byTooltip('Thông báo'));
        await tester.pumpAndSettle();
        expect(dot, findsWidgets);
        expect(
          tester.widget<Badge>(dot.first).backgroundColor,
          const Color(0xFFEF3340),
        );
        unread.value = false;
        await tester.pumpAndSettle();
        expect(dot, findsNothing);
        unread.value = true;
      }
      await tester.pumpWidget(const SizedBox());
      unread.dispose();
    },
  );

  testWidgets(
    'An event during notification initialization triggers one fresh read afterwards',
    (tester) async {
      final pending = Completer<ResponseBody>();
      h.adapter.on('GET', 'notifications', (_) => pending.future);
      final session = NotificationSession(h.dependencies);
      await settleReads(tester);
      expect(h.adapter.called('GET', 'notifications'), hasLength(1));
      await session.refresh();
      await session.refresh();
      h.adapter.json('GET', 'notifications', notificationPage(1));
      pending.complete(
        envelope({
          'items': [],
          'unread_count': 0,
          'pagination': {'after': null, 'has_next': false},
        }),
      );
      await settleReads(tester);
      expect(h.adapter.called('GET', 'notifications'), hasLength(2));
      expect(session.value, isTrue);
      session.dispose();
    },
  );
}
