import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app.dart';
import 'package:it4788_btl/app/app_dependencies.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/core/config/app_config.dart';
import 'package:it4788_btl/core/network/api_client.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/core/storage/json_cache.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:it4788_btl/features/posts/post_card.dart';
import 'package:it4788_btl/features/posts/post_detail_screen.dart';
import 'package:it4788_btl/features/profile/profile_content_screen.dart';
import 'package:it4788_btl/features/question_bank/question_bank_routes.dart';
import 'package:it4788_btl/features/question_bank/submission_detail_screen.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../../support/fakes.dart';
import '../auth/auth_test.dart' show AuthAdapter, response;
import '../posts/posts_test.dart' show postJson, pageJson, testSession;
import 'profile_relationships_test.dart' show statsJson;
import '../question_bank/qb_fakes.dart' show summaryJson, detailJson, page;

void main() {
  late AppDependencies d;
  late AuthAdapter adapter;
  late FakeConnection connection;
  late SocialChanges changes;
  late Map<String, dynamic> post;
  setUp(() async {
    final session = SessionStore(MemoryStore());
    await session.save(testSession);
    adapter = AuthAdapter();
    connection = FakeConnection();
    final config = AppConfig();
    d = AppDependencies(
      config: config,
      session: session,
      connection: connection,
      cache: JsonCache(MemoryStore()),
      drafts: DraftStore(MemoryStore()),
      api: ApiClient(
        config: config,
        session: session,
        connection: connection,
        dio: Dio()..httpClientAdapter = adapter,
      ),
    );
    changes = SocialChanges(session);
    post = postJson();
    adapter.respond = (request) async {
      if (request.path.endsWith('relationship-stats')) {
        return response(200, statsJson(8, true));
      }
      if (request.path.startsWith('users/')) {
        return response(200, pageJson([post]));
      }
      if (request.path == 'posts/10') return response(200, post);
      if (request.path == 'react') {
        post = {...post, 'my_reaction': 'LIKE', 'react_count': 3};
        return response(200, {'my_reaction': 'LIKE', 'total_count': 3});
      }
      return response(200, pageJson([]));
    };
  });
  tearDown(() {
    changes.dispose();
    d.dispose();
  });

  Widget host(String id, {bool sessions = false}) => SqbApp(
    dependencies: d,
    protectedRoutes: QuestionBankRoutes.routes,
    tabBuilders: {
      AppTab.feed: (_) => ProfileContentScreen(
        userId: id,
        changes: changes,
        sessions: sessions,
      ),
      AppTab.profile: (_) => const Text('Cá nhân khác'),
    },
  );

  testWidgets(
    'Own profile proposal opens the existing detail and refreshes on return',
    (tester) async {
      var status = 'PENDING';
      var deleted = false;
      adapter.respond = (request) async {
        if (request.path == 'users/7/sessions') {
          return response(
            200,
            page(deleted ? [] : [summaryJson(40, status: status)]),
          );
        }
        if (request.path == 'sessions/my-submissions/40') {
          return response(200, detailJson(40, status: status));
        }
        return response(200, page([]));
      };
      await tester.pumpWidget(host('7', sessions: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bộ câu hỏi 40'));
      await tester.pumpAndSettle();
      expect(find.byType(SubmissionDetailScreen), findsOneWidget);
      expect(
        tester
            .widget<SubmissionDetailScreen>(find.byType(SubmissionDetailScreen))
            .sessionId,
        40,
      );
      expect(find.byType(NavigationBar), findsOneWidget);
      status = 'RESOLVED';
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Đã xử lý'), findsOneWidget);
      await tester.tap(find.text('Bộ câu hỏi 40'));
      await tester.pumpAndSettle();
      deleted = true;
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Bộ câu hỏi 40'), findsNothing);
      expect(find.text('Chưa có nội dung'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final id in ['7', '8']) {
    testWidgets(
      'Profile $id uses feed cards, likes, details and back synchronization',
      (tester) async {
        post = {
          ...post,
          'author': {'user_id': int.parse(id), 'full_name': 'Chủ hồ sơ'},
        };
        await tester.pumpWidget(host(id));
        await tester.pumpAndSettle();
        expect(find.byType(PostCard), findsOneWidget);
        expect(
          adapter.requests.any((r) => r.path == 'users/$id/posts'),
          isTrue,
        );
        expect(
          adapter.requests.any((r) => r.path == 'activity-feeds'),
          isFalse,
        );
        await tester.tap(find.byTooltip('Thích'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Đã thích'), findsOneWidget);
        await tester.tap(find.byTooltip('Bình luận'));
        await tester.pumpAndSettle();
        expect(find.byType(PostDetailScreen), findsOneWidget);
        expect(find.text('Xin chào 👋'), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Đã thích'), findsOneWidget);
        expect(
          tester.widget<PostCard>(find.byType(PostCard)).post.reactCount,
          3,
        );
        await tester.tap(find.byTooltip('Tùy chọn bài viết'));
        await tester.pumpAndSettle();
        expect(
          find.text(id == '7' ? 'Sửa bài viết' : 'Báo cáo bài viết'),
          findsOneWidget,
        );
        await tester.tap(find.text('Xem chi tiết bài viết'));
        await tester.pumpAndSettle();
        expect(find.byType(PostDetailScreen), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xin chào 👋'));
        await tester.pumpAndSettle();
        expect(find.byType(PostDetailScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final viewer in ['owner', 'friend', 'stranger']) {
    testWidgets('Profile privacy displays correct scopes for $viewer', (
      tester,
    ) async {
      final id = viewer == 'owner' ? '7' : '8';
      adapter.respond = (request) async {
        if (request.path.endsWith('relationship-stats')) {
          return response(200, statsJson(8, viewer == 'friend'));
        }
        if (request.path == 'users/$id/posts') {
          return response(
            200,
            pageJson([
              for (final mode in ['PUBLIC', 'FRIENDS', 'ONLY_ME'])
                {
                  ...postJson(
                    10 + ['PUBLIC', 'FRIENDS', 'ONLY_ME'].indexOf(mode),
                  ),
                  'content': mode,
                  'visibility': mode,
                  'author': {
                    'user_id': int.parse(id),
                    'full_name': 'Chủ hồ sơ',
                  },
                },
            ]),
          );
        }
        return response(200, pageJson([]));
      };
      await tester.pumpWidget(host(id));
      await tester.pumpAndSettle();
      expect(find.text('PUBLIC'), findsOneWidget);
      expect(
        find.text('FRIENDS'),
        viewer == 'stranger' ? findsNothing : findsOneWidget,
      );
      expect(
        find.text('ONLY_ME'),
        viewer == 'owner' ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Detail composer stays above the persistent bar with keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
    });
    await tester.pumpWidget(host('7'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bình luận'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    expect(
      tester.getBottomLeft(field).dy,
      lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(field).dy,
      lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
    );
    await tester.enterText(field, 'Bản nháp');
    await tester.tap(find.byTooltip('Cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('Cá nhân khác'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Profile feed retains cache offline and removes content on access denial',
    (tester) async {
      await tester.pumpWidget(host('7'));
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(host('7'));
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsOneWidget);
      connection.change(ConnectionStatus.available);
      adapter.respond = (_) async => response(403, null, code: 'ACCESS_DENIED');
      changes.invalidate();
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(host('7'));
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'A blocked profile never requests posts; blocking an open profile clears it',
    (tester) async {
      post = {
        ...post,
        'author': {'user_id': 8, 'full_name': 'Chủ hồ sơ'},
      };
      await tester.pumpWidget(host('8'));
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsOneWidget);
      await changes.mutate(() async {}, blockedUserId: '8');
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      adapter.requests.clear();
      adapter.respond = (_) async => response(200, {
        ...statsJson(8),
        'relationship_with_me': {'blocked': true},
      });
      await tester.pumpWidget(host('8'));
      await tester.pumpAndSettle();
      expect(adapter.requests.any((r) => r.path == 'users/8/posts'), isFalse);
      expect(find.byType(PostCard), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
