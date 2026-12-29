import 'package:it4788_btl/core/widgets/sqb_select.dart';

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_dependencies.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/config/app_config.dart';
import 'package:it4788_btl/core/network/api_client.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/core/storage/json_cache.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:it4788_btl/features/feed/feed_repository.dart';
import 'package:it4788_btl/features/feed/feed_screen.dart';
import 'package:it4788_btl/features/posts/comments_screen.dart';
import 'package:it4788_btl/features/posts/post_card.dart';
import 'package:it4788_btl/features/posts/post_detail_screen.dart';
import 'package:it4788_btl/features/posts/post_composer_screen.dart';
import 'package:it4788_btl/features/posts/post_models.dart';
import 'package:it4788_btl/features/posts/posts_repository.dart';
import 'package:it4788_btl/features/posts/report_post_screen.dart';
import 'package:it4788_btl/features/posts/post_author_link.dart';
import 'package:it4788_btl/features/posts/post_composer_sheet.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/features/profile/profile_models.dart';

import '../../support/fakes.dart';
import '../auth/auth_test.dart' show AuthAdapter, response;
import 'posts_test.dart' show postJson, pageJson, testSession;

class _RouteObserver extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
    super.didPush(route, previousRoute);
  }
}

void main() {
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);
  late AppDependencies dependencies;
  late AuthAdapter adapter;
  late FakeConnection connection;

  setUp(() async {
    adapter = AuthAdapter();
    connection = FakeConnection();
    final session = SessionStore(MemoryStore());
    await session.save(testSession);
    final config = AppConfig();
    dependencies = AppDependencies(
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
  });
  tearDown(() => dependencies.dispose());
  Widget host(
    Widget child, {
    double scale = 1,
    double keyboard = 0,
    Map<String, WidgetBuilder> routes = const {},
  }) => AppScope(
    dependencies: dependencies,
    child: MaterialApp(
      theme: AppTheme.light,
      routes: routes,
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          viewInsets: EdgeInsets.only(bottom: keyboard),
        ),
        child: page!,
      ),
      home: child,
    ),
  );
  testWidgets('Composer selects and restores friends visibility', (
    tester,
  ) async {
    await tester.pumpWidget(host(const PostComposerScreen()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(SqbSelect<String>));
    await tester.tap(find.byType(SqbSelect<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bạn bè').last);
    await tester.pumpAndSettle();
    expect(find.text('Bạn bè'), findsOneWidget);
    final draft = await dependencies.drafts.read(userId: '7', name: 'post/new');
    expect(draft?['visibility'], 'FRIENDS');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(host(const PostComposerScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Bạn bè'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Overlapping comment mutations reconcile latest total without replacing a confirmed like',
    (tester) async {
      adapter.respond = (r) async =>
          response(200, r.path == 'posts/10' ? postJson() : pageJson([]));
      await tester.pumpWidget(host(const PostDetailScreen(id: 10)));
      await tester.pumpAndSettle();
      final first = Completer<ResponseBody>();
      final second = Completer<ResponseBody>();
      var reads = 0;
      adapter.respond = (r) async {
        if (r.path == 'react') {
          return response(200, {'my_reaction': 'LIKE', 'total_count': 8});
        }
        if (r.path == 'posts/10') {
          ++reads;
          if (reads == 2) return response(200, postJson());
          return reads == 1 ? first.future : second.future;
        }
        return response(200, pageJson([]));
      };
      final comments = tester.widget<CommentsScreen>(
        find.byType(CommentsScreen),
      );
      comments.onMutation!();
      await tester.pumpAndSettle();
      comments.onMutation!();
      await tester.tap(find.byTooltip('Thích'));
      await tester.pumpAndSettle();
      first.complete(response(200, {...postJson(), 'comment_count': 1}));
      await tester.pumpAndSettle();
      expect(reads, 3);
      second.complete(response(200, {...postJson(), 'comment_count': 2}));
      await tester.pumpAndSettle();
      final post = tester.widget<PostCard>(find.byType(PostCard)).post;
      expect(post.commentCount, 2);
      expect(post.reactCount, 8);
      expect(post.liked, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  void small(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget likeCard({Post? post, ValueChanged<Post>? changed}) => host(
    Scaffold(
      body: PostCard(
        post: post ?? Post.fromJson(postJson()),
        repository: PostsRepository(dependencies.api),
        onChanged: changed ?? (_) {},
        onUnavailable: () {},
      ),
    ),
  );

  Finder likeCount(String count) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) =>
          widget is Tooltip &&
          {'Thích', 'Đã thích', 'Kiểm tra lượt thích'}.contains(widget.message),
    ),
    matching: find.text(count),
  );

  testWidgets(
    'Separate compose button keeps selected tab and restores draft on reopening',
    (tester) async {
      small(tester);
      adapter.respond = (_) async => response(200, pageJson([]));
      await tester.pumpWidget(
        host(
          AppShell(
            builders: {
              AppTab.feed: (_) => const Text('Nội dung bảng tin'),
              AppTab.messages: (_) => const Text('Danh sách tin nhắn'),
            },
            onComposePost: (context) async {
              await showPostComposer(context);
            },
          ),
        ),
      );
      await tester.tap(find.byTooltip('Tin nhắn'));
      await tester.pumpAndSettle();
      expect(find.text('Danh sách tin nhắn'), findsOneWidget);
      final before = tester
          .widget<NavigationBar>(find.byType(NavigationBar))
          .selectedIndex;
      final bar = tester.getRect(find.byType(NavigationBar));
      expect(
        tester.getCenter(find.byTooltip('Tạo bài viết')).dx,
        greaterThan(bar.right),
      );
      await tester.tap(find.byTooltip('Tạo bài viết'));
      await tester.pumpAndSettle();
      expect(find.byType(PostComposerScreen), findsOneWidget);
      expect(
        tester.getRect(find.byType(PostComposerScreen)).top,
        greaterThan(0),
      );
      await tester.enterText(find.byType(TextField), 'Nháp tạo từ thanh dưới');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(PostComposerScreen), findsNothing);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        before,
      );
      await tester.tap(find.byTooltip('Tạo bài viết'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp tạo từ thanh dưới',
      );
      await tester.drag(find.text('Tạo bài viết'), const Offset(0, 130));
      await tester.pumpAndSettle();
      expect(find.byType(PostComposerScreen), findsNothing);
      await tester.tap(find.byTooltip('Tạo bài viết'));
      await tester.pumpAndSettle();
      expect(find.text('Nháp tạo từ thanh dưới'), findsOneWidget);
      await tester.drag(find.byType(ListView).last, const Offset(0, 450));
      await tester.pumpAndSettle();
      expect(find.byType(PostComposerScreen), findsNothing);
      expect(find.text('Danh sách tin nhắn'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Compose sheet fits large text and keyboard; POST blocks closing until confirmed',
    (tester) async {
      small(tester);
      final submitted = Completer<ResponseBody>();
      adapter.respond = (r) async =>
          r.method == 'POST' ? submitted.future : response(200, pageJson([]));
      int? created;
      await tester.pumpWidget(
        host(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  created = await showPostComposer(context);
                },
                child: const Text('Mở trình soạn'),
              ),
            ),
          ),
          scale: 1.5,
          keyboard: 220,
        ),
      );
      await tester.tap(find.text('Mở trình soạn'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Nội dung hợp lệ');
      final send = find.widgetWithText(FilledButton, 'Đăng bài');
      await tester.scrollUntilVisible(
        send,
        180,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(send);
      await tester.pumpAndSettle();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Đóng trình soạn bài',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PostComposerScreen), findsOneWidget);
      submitted.complete(response(200, postJson()));
      await tester.pumpAndSettle();
      expect(created, 10);
      expect(find.byType(PostComposerScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Comments loading has no animated spinner and displays the eventual response',
    (tester) async {
      final pending = Completer<ResponseBody>();
      adapter.respond = (_) => pending.future;
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Đang tải…'), findsWidgets);
      pending.complete(
        response(
          200,
          pageJson([
            {
              'comment_id': 101,
              'content': 'Bình luận đã tải xong',
              'author': {'user_id': 8, 'full_name': 'Bạn cùng lớp'},
            },
          ]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bình luận đã tải xong'), findsOneWidget);
    },
  );

  testWidgets(
    'Comment avatar and name open the existing profile without losing draft',
    (tester) async {
      final parent = {
        'comment_id': 101,
        'content': 'Mình cùng trao đổi nhé',
        'author': {'user_id': 8, 'full_name': 'Bạn cùng lớp'},
      };
      adapter.respond = (r) async => response(200, pageJson([parent]));
      final visited = <Object?>[];
      await tester.pumpWidget(
        host(
          const CommentsScreen(postId: 10),
          routes: {
            ProfileRoutes.user: (context) {
              visited.add(ModalRoute.of(context)!.settings.arguments);
              return Scaffold(
                appBar: AppBar(),
                body: const Text('Hồ sơ được chọn'),
              );
            },
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Giữ nháp khi xem hồ sơ');
      final links = find.byType(PostAuthorLink);
      for (var index = 0; index < 2; index++) {
        await tester.tap(links.at(index));
        await tester.pumpAndSettle();
        expect(find.text('Hồ sơ được chọn'), findsOneWidget);
        expect(visited.last, '8');
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Giữ nháp khi xem hồ sơ',
        );
      }
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    'Post menu offers own actions and only dispatches the selection',
    (tester) async {
      String? action;
      var opens = 0;
      final json = postJson();
      final post = Post.fromJson(json);
      await tester.pumpWidget(
        host(
          Scaffold(
            body: PostCard(
              post: post,
              repository: PostsRepository(dependencies.api),
              onChanged: (_) {},
              onUnavailable: () {},
              onOpen: () => opens++,
              onAction: (value) => action = value,
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Tùy chọn bài viết'));
      await tester.pumpAndSettle();
      final owner = post.author.id?.toString() == testSession.userId;
      expect(find.text('Xóa bài viết'), owner ? findsOneWidget : findsNothing);
      expect(
        find.text('Báo cáo bài viết'),
        owner ? findsNothing : findsOneWidget,
      );
      expect(adapter.requests, isEmpty);
      await tester.tap(find.text(owner ? 'Xóa bài viết' : 'Báo cáo bài viết'));
      await tester.pumpAndSettle();
      expect(action, owner ? 'delete' : 'report');
      expect(opens, 0);
      expect(adapter.requests, isEmpty);
      await tester.tap(find.byTooltip('Tùy chọn bài viết'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem chi tiết bài viết'));
      await tester.pumpAndSettle();
      expect(opens, 1);
    },
  );

  for (final owner in [true, false]) {
    testWidgets(
      'Post delete shortcut rechecks owner=$owner and requires confirmation',
      (tester) async {
        final fresh = postJson();
        if (!owner) fresh['author'] = {'user_id': 8, 'full_name': 'Bạn học'};
        adapter.respond = (request) async =>
            response(200, request.path == 'comments' ? pageJson([]) : fresh);
        await tester.pumpWidget(
          host(
            PostDetailScreen(
              id: 10,
              initial: Post.fromJson(postJson()),
              initialAction: 'delete',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Xóa bài viết?'),
          owner ? findsOneWidget : findsNothing,
        );
        expect(
          adapter.requests.where((r) => r.path == 'posts/10'),
          hasLength(1),
        );
        expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
        if (owner) {
          await tester.tap(find.text('Hủy'));
          await tester.pumpAndSettle();
          expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
        }
      },
    );
  }

  testWidgets('Post avatar opens author profile instead of post detail', (
    tester,
  ) async {
    var details = 0;
    String? profile;
    await tester.pumpWidget(
      host(
        Scaffold(
          body: PostCard(
            post: Post.fromJson(postJson()),
            repository: PostsRepository(dependencies.api),
            onChanged: (_) {},
            onUnavailable: () {},
            onOpen: () => details++,
          ),
        ),
        routes: {
          ProfileRoutes.user: (context) {
            profile = ModalRoute.of(context)!.settings.arguments.toString();
            return const Scaffold(body: Text('Hồ sơ tác giả'));
          },
        },
      ),
    );
    await tester.tap(find.byType(PostAuthorLink).first);
    await tester.pumpAndSettle();
    expect(profile, Post.fromJson(postJson()).author.id.toString());
    expect(details, 0);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('Missing author ID never opens an invented profile', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const Scaffold(
          body: PostAuthorLink(
            author: PostAuthor(null, 'Người dùng', ''),
            child: Text('Không có ID'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Không có ID'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(adapter.requests, isEmpty);
  });

  testWidgets(
    'Post comments open a detail page containing the post and preserve feed position on Back',
    (tester) async {
      final observer = _RouteObserver();
      final postScroll = ScrollController();
      adapter.respond = (r) async =>
          response(200, r.path == 'comments' ? pageJson([]) : postJson());
      await tester.pumpWidget(
        AppScope(
          dependencies: dependencies,
          child: MaterialApp(
            theme: AppTheme.light,
            navigatorObservers: [observer],
            home: Scaffold(
              body: ListView(
                controller: postScroll,
                children: [
                  PostCard(
                    post: Post.fromJson(postJson()),
                    repository: PostsRepository(dependencies.api),
                    onChanged: (_) {},
                    onUnavailable: () {},
                  ),
                  const SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Bình luận'));
      await tester.pumpAndSettle();
      expect(find.byType(CommentsScreen), findsOneWidget);
      expect(find.text('Xin chào 👋'), findsOneWidget);
      final rect = tester.getRect(find.byType(CommentsScreen));
      expect(rect.top, greaterThan(0));
      expect(rect.height, lessThan(tester.view.physicalSize.height));
      expect(observer.pushes, 2);
      expect(find.byType(PostDetailScreen), findsOneWidget);
      expect(postScroll.offset, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CommentsScreen), findsNothing);
      expect(observer.pushes, 2);
      await tester.pumpWidget(const SizedBox.shrink());
      postScroll.dispose();
    },
  );

  testWidgets('Nested conversation fits 320px, double text size and keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    adapter.respond = (r) async => response(
      200,
      pageJson([
        {
          'comment_id': r.queryParameters['parent_comment_id'] == 101
              ? 102
              : 101,
          'content': 'Trao đổi có tiếng Việt và emoji 😊',
          'author': {
            'user_id': 8,
            'full_name': 'Người dùng có họ tên rất dài để kiểm tra',
          },
          'created_at': '2026-01-01T09:00:00Z',
        },
      ]),
    );
    await tester.pumpWidget(
      host(const CommentsScreen(postId: 10), scale: 2, keyboard: 220),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('reply-101')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reply-101')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nội dung đang soạn');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Gửi bình luận'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Post preview reads just one comment and opens its direct thread',
    (tester) async {
      adapter.respond = (r) async => response(
        200,
        pageJson(
          r.queryParameters['parent_comment_id'] == null
              ? [
                  {
                    'comment_id': 101,
                    'content': 'Xem trước một bình luận',
                    'author': {'user_id': 8, 'full_name': 'Bạn học'},
                  },
                ]
              : [],
        ),
      );
      await tester.pumpWidget(
        likeCard(post: Post.fromJson({...postJson(), 'comment_count': 3})),
      );
      await tester.pumpAndSettle();
      expect(find.text('Xem trước một bình luận'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.queryParameters['limit'], 1);
      await tester.tap(find.text('Xem trước một bình luận'));
      await tester.pumpAndSettle();
      expect(find.byType(CommentsScreen), findsOneWidget);
      expect(adapter.requests.last.queryParameters['parent_comment_id'], 101);
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    'A changed post comment count reloads its preview instead of retaining deleted content',
    (tester) async {
      var version = 0;
      adapter.respond = (r) async => response(
        200,
        pageJson([
          {
            'comment_id': version == 0 ? 101 : 102,
            'content': version == 0
                ? 'Bình luận đã xóa sau đó'
                : 'Bình luận còn lại',
            'author': {'user_id': 8, 'full_name': 'Bạn học'},
          },
        ]),
      );
      await tester.pumpWidget(
        likeCard(post: Post.fromJson({...postJson(), 'comment_count': 2})),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bình luận đã xóa sau đó'), findsOneWidget);
      version = 1;
      await tester.pumpWidget(
        likeCard(post: Post.fromJson({...postJson(), 'comment_count': 1})),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bình luận đã xóa sau đó'), findsNothing);
      expect(find.text('Bình luận còn lại'), findsOneWidget);
      expect(adapter.requests, hasLength(2));
    },
  );

  testWidgets(
    'Reply preview uses newest API result rather than unordered bundled replies',
    (tester) async {
      adapter.respond = (r) async => response(
        200,
        pageJson(
          r.queryParameters['parent_comment_id'] == 101
              ? [
                  {
                    'comment_id': 103,
                    'content': 'Phản hồi mới nhất',
                    'reply_count': 7,
                    'author': {'user_id': 8, 'full_name': 'Bạn học'},
                  },
                ]
              : [
                  {
                    'comment_id': 101,
                    'content': 'Bình luận cha',
                    'reply_count': 2,
                    'author': {'user_id': 8, 'full_name': 'Bạn học'},
                    'replies': [
                      {
                        'comment_id': 102,
                        'content': 'Phản hồi cũ gửi kèm',
                        'author': {'user_id': 8, 'full_name': 'Bạn học'},
                      },
                    ],
                  },
                ],
        ),
      );
      await tester.pumpWidget(
        host(const CommentsScreen(postId: 10, threadedPages: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Phản hồi mới nhất'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('preview-replies-103')),
          matching: find.text('7'),
        ),
        findsOneWidget,
      );
      expect(find.text('Phản hồi cũ gửi kèm'), findsNothing);
      final previewRequest = adapter.requests.singleWhere(
        (r) => r.queryParameters['parent_comment_id'] == 101,
      );
      expect(previewRequest.queryParameters['sort'], 'newest');
      expect(previewRequest.queryParameters['limit'], 1);
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    'Deleting the last direct reply changes the page header to zero after confirmation',
    (tester) async {
      final parent = PostComment.fromJson({
        'comment_id': 101,
        'content': 'Bình luận cha',
        'reply_count': 1,
        'author': {'user_id': 8, 'full_name': 'Bạn học'},
      });
      adapter.respond = (r) async => response(
        200,
        r.method == 'DELETE'
            ? null
            : pageJson([
                {
                  'comment_id': 102,
                  'content': 'Phản hồi cuối',
                  'author': {'user_id': 7, 'full_name': 'Sinh viên'},
                },
              ]),
      );
      await tester.pumpWidget(
        host(
          CommentsScreen(
            postId: 10,
            parentId: 101,
            parentComment: parent,
            threadedPages: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Xóa bình luận'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa'));
      await tester.pumpAndSettle();
      expect(find.text('Phản hồi cuối'), findsNothing);
      expect(find.text('0'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    },
  );

  for (final lostResponse in [false, true]) {
    testWidgets(
      'Own comment detail can be deleted and disappears (lostResponse=$lostResponse)',
      (tester) async {
        var deleted = false;
        final comment = {
          'comment_id': 101,
          'content': 'Bình luận của tôi',
          'author': {'user_id': 7, 'full_name': 'Sinh viên'},
        };
        adapter.respond = (r) async {
          if (r.method == 'DELETE') {
            expect(r.path, 'comments/101');
            deleted = true;
            if (lostResponse) {
              throw DioException(
                requestOptions: r,
                type: DioExceptionType.receiveTimeout,
              );
            }
            return response(200, null);
          }
          return response(
            200,
            pageJson(
              r.queryParameters['parent_comment_id'] == 101
                  ? []
                  : [
                      deleted ? {'comment_id': 101, 'deleted': true} : comment,
                    ],
            ),
          );
        };
        await tester.pumpWidget(
          host(const CommentsScreen(postId: 10, threadedPages: true)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bình luận của tôi'));
        await tester.pumpAndSettle();
        expect(find.byType(CommentsScreen), findsOneWidget);
        expect(
          tester.widget<CommentsScreen>(find.byType(CommentsScreen)).parentId,
          101,
        );
        expect(find.byTooltip('Xóa bình luận'), findsOneWidget);
        await tester.tap(find.byTooltip('Xóa bình luận'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xóa'));
        await tester.pumpAndSettle();
        if (lostResponse) {
          expect(find.text('Bình luận của tôi'), findsOneWidget);
          await tester.tap(find.byTooltip('Kiểm tra kết quả xóa'));
          await tester.pumpAndSettle();
        }
        expect(
          tester.widget<CommentsScreen>(find.byType(CommentsScreen)).parentId,
          isNull,
        );
        expect(find.text('Bình luận của tôi'), findsNothing);
        expect(find.text('Bình luận không còn hiển thị.'), findsNothing);
        expect(find.text('Chưa có bình luận'), findsOneWidget);
        expect(
          adapter.requests.where((r) => r.method == 'DELETE'),
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets(
    'Other authors have no delete action on comment detail; deleted rows are hidden',
    (tester) async {
      adapter.respond = (r) async => response(
        200,
        pageJson(
          r.queryParameters['parent_comment_id'] == 101
              ? []
              : [
                  {'comment_id': 100, 'deleted': true},
                  {
                    'comment_id': 101,
                    'content': 'Bình luận của bạn',
                    'author': {'user_id': 8, 'full_name': 'Bạn học'},
                  },
                ],
        ),
      );
      await tester.pumpWidget(
        host(const CommentsScreen(postId: 10, threadedPages: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bình luận không còn hiển thị.'), findsNothing);
      expect(find.text('Người dùng'), findsNothing);
      await tester.tap(find.text('Bình luận của bạn'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Xóa bình luận'), findsNothing);
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Deleting a reply from its own page updates the parent counter and keeps other replies',
    (tester) async {
      var deleted = false;
      adapter.respond = (r) async {
        if (r.method == 'DELETE') {
          deleted = true;
          return response(200, null);
        }
        final parent = r.queryParameters['parent_comment_id'];
        return response(
          200,
          pageJson(
            parent == 102
                ? []
                : parent == 101
                ? [
                    deleted
                        ? {'comment_id': 102, 'deleted': true}
                        : {
                            'comment_id': 102,
                            'parent_comment_id': 101,
                            'content': 'Phản hồi của tôi',
                            'author': {'user_id': 7, 'full_name': 'Sinh viên'},
                          },
                    {
                      'comment_id': 103,
                      'parent_comment_id': 101,
                      'content': 'Phản hồi còn lại',
                      'author': {'user_id': 8, 'full_name': 'Bạn học'},
                    },
                  ]
                : [
                    {
                      'comment_id': 101,
                      'content': 'Bình luận gốc',
                      'reply_count': deleted ? 1 : 2,
                      'author': {'user_id': 8, 'full_name': 'Bạn học'},
                    },
                  ],
          ),
        );
      };
      await tester.pumpWidget(
        host(const CommentsScreen(postId: 10, threadedPages: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bình luận gốc'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phản hồi của tôi').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Xóa bình luận'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CommentsScreen>(find.byType(CommentsScreen)).parentId,
        101,
      );
      expect(find.text('Phản hồi của tôi'), findsNothing);
      expect(find.text('Bình luận không còn hiển thị.'), findsNothing);
      expect(find.text('Phản hồi còn lại'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reply-103')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(find.text('1'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Comment pages load only direct replies, preserve drafts and send to the open parent',
    (tester) async {
      final parent = {
        'comment_id': 101,
        'content': 'Cấp gốc',
        'author': {'user_id': 8, 'full_name': 'Bạn học'},
      };
      final child = {
        'comment_id': 102,
        'parent_comment_id': 101,
        'content': 'Cấp con',
        'author': {'user_id': 8, 'full_name': 'Bạn học'},
      };
      adapter.respond = (r) async {
        if (r.path == 'users/8/relationship-stats') {
          return response(200, {
            'user_id': 8,
            'relationship_with_me': {'blocked': false},
          });
        }
        if (r.method == 'POST') {
          expect(r.data['parent_comment_id'], 102);
          return response(200, {
            'comment_id': 103,
            'content': 'Phản hồi sâu',
            'author': {'user_id': 7, 'full_name': 'Sinh viên'},
          });
        }
        return response(
          200,
          pageJson(
            r.queryParameters['parent_comment_id'] == 101
                ? [child]
                : r.queryParameters['parent_comment_id'] == 102
                ? []
                : [parent],
          ),
        );
      };
      await tester.pumpWidget(
        host(const CommentsScreen(postId: 10, threadedPages: true)),
      );
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(1));
      await tester.enterText(find.byType(TextField), 'Nháp gốc');
      await tester.tap(find.byKey(const ValueKey('reply-101')));
      await tester.pumpAndSettle();
      expect(find.text('Cấp gốc'), findsOneWidget);
      expect(find.text('Cấp con'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Nháp con');
      await tester.tap(find.byKey(const ValueKey('reply-102')));
      await tester.pumpAndSettle();
      expect(find.text('Cấp gốc'), findsNothing);
      expect(find.text('Cấp con'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Phản hồi sâu');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.text('Phản hồi sâu'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp con',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp gốc',
      );
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    },
  );

  testWidgets(
    'Changing comment order resets cursor and sends the supported API sort',
    (tester) async {
      adapter.respond = (r) async => response(
        200,
        pageJson(
          [
            {
              'comment_id': r.queryParameters['sort'] == 'oldest' ? 1 : 9,
              'content': r.queryParameters['sort'] == 'oldest'
                  ? 'Bình luận cũ'
                  : 'Bình luận mới',
              'author': {'user_id': 8, 'full_name': 'Bạn học'},
            },
          ],
          next: true,
          after: 9,
        ),
      );
      await tester.pumpWidget(
        host(const CommentsScreen(postId: 10, threadedPages: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mới nhất'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cũ nhất').last);
      await tester.pumpAndSettle();
      expect(find.text('Bình luận cũ'), findsOneWidget);
      expect(find.text('Bình luận mới'), findsNothing);
      expect(adapter.requests.last.queryParameters['sort'], 'oldest');
      expect(adapter.requests.last.queryParameters['after'], isNull);
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  testWidgets(
    'Detail comments fit large font and keyboard and restore draft after reopening',
    (tester) async {
      small(tester);
      adapter.respond = (r) async =>
          response(200, r.path == 'comments' ? pageJson([]) : postJson());
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PostDetailScreen(id: 10),
                  ),
                ),
                child: const Text('Mở bài'),
              ),
            ),
          ),
          scale: 1.4,
          keyboard: 220,
        ),
      );
      await tester.tap(find.text('Mở bài'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Bình luận'));
      await tester.tap(find.byTooltip('Bình luận'));
      await tester.pumpAndSettle();
      expect(find.byType(CommentsScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Nháp trong cửa sổ');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(PostDetailScreen), findsNothing);
      await tester.tap(find.text('Mở bài'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp trong cửa sổ',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CommentsScreen), findsNothing);
      expect(find.byType(PostDetailScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Replies stay inline, preserve separate drafts and submit to the selected parent',
    (tester) async {
      final parent = {
        'comment_id': 101,
        'content': 'Bình luận cha',
        'reply_count': 1,
        'author': {'user_id': 8, 'full_name': 'Bạn cùng lớp'},
      };
      final reply = {
        'comment_id': 102,
        'content': 'Phản hồi trước',
        'author': {'user_id': 8, 'full_name': 'Bạn cùng lớp'},
      };
      final sent = {
        'comment_id': 103,
        'content': 'Phản hồi của tôi',
        'author': {'user_id': 7, 'full_name': 'Sinh viên'},
      };
      var posted = false;
      adapter.respond = (r) async {
        if (r.path == 'users/8/relationship-stats') {
          return response(200, {
            'user_id': 8,
            'relationship_with_me': {'blocked': false},
          });
        }
        if (r.method == 'POST') {
          posted = true;
          expect((r.data as Map)['parent_comment_id'], 101);
          return response(200, sent);
        }
        return response(
          200,
          pageJson(
            r.queryParameters['parent_comment_id'] == 101
                ? [if (posted) sent, reply]
                : [parent],
          ),
        );
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Nháp bình luận gốc');
      await tester.tap(find.byKey(const ValueKey('reply-101')));
      await tester.pumpAndSettle();
      expect(find.byType(CommentsScreen), findsOneWidget);
      expect(find.text('Bình luận cha'), findsOneWidget);
      expect(find.text('Phản hồi trước'), findsOneWidget);
      expect(find.text('Đang trả lời Bạn cùng lớp'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Nháp phản hồi');
      await tester.tap(find.byTooltip('Hủy trả lời'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp bình luận gốc',
      );
      await tester.tap(find.byKey(const ValueKey('reply-101')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp phản hồi',
      );
      await tester.enterText(find.byType(TextField), 'Phản hồi của tôi');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.text('Phản hồi của tôi'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reply-101')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(find.byType(CommentsScreen), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
      expect(
        (await dependencies.drafts.read(
          userId: '7',
          name: 'comment/10/root',
        ))!['content'],
        'Nháp bình luận gốc',
      );
      expect(
        (await dependencies.drafts.read(
          userId: '7',
          name: 'comment/10/101',
        ))!['content'],
        '',
      );
    },
  );

  testWidgets(
    'A fresh paged parent total supersedes a previous local reply adjustment',
    (tester) async {
      var removed = false, freshTotal = 4;
      adapter.respond = (r) async {
        if (r.method == 'DELETE') {
          removed = true;
          return response(200, null);
        }
        return response(
          200,
          r.queryParameters['parent_comment_id'] == 101
              ? pageJson(
                  [
                    if (!removed)
                      {
                        'comment_id': 102,
                        'content': 'Phản hồi của tôi',
                        'author': {'user_id': 7, 'full_name': 'Sinh viên'},
                      },
                  ],
                  next: true,
                  after: 102,
                )
              : pageJson([
                  {
                    'comment_id': 101,
                    'content': 'Bình luận cha',
                    'reply_count': freshTotal,
                    'author': {'user_id': 8, 'full_name': 'Bạn học'},
                  },
                ]),
        );
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reply-101')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Xóa bình luận'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa'));
      await tester.pumpAndSettle();
      final counter = find.descendant(
        of: find.byKey(const ValueKey('reply-101')),
        matching: find.byType(Text),
      );
      expect(tester.widget<Text>(counter).data, '3');
      freshTotal = 1;
      final refresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      await refresh;
      expect(tester.widget<Text>(counter).data, '1');
      freshTotal = 4;
      final nextRefresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      await nextRefresh;
      expect(tester.widget<Text>(counter).data, '4');
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    },
  );

  for (final paged in [false, true]) {
    testWidgets('Deleting a reply updates its parent count (paged=$paged)', (
      tester,
    ) async {
      final parent = {
        'comment_id': 101,
        'content': 'Bình luận cha',
        'reply_count': paged ? 4 : 1,
        'author': {'user_id': 8, 'full_name': 'Bạn cùng lớp'},
      };
      final reply = {
        'comment_id': 102,
        'content': 'Phản hồi sẽ xóa',
        'author': {'user_id': 7, 'full_name': 'Sinh viên'},
      };
      final deletion = Completer<ResponseBody>();
      adapter.respond = (r) async {
        if (r.method == 'DELETE') return deletion.future;
        return response(
          200,
          r.queryParameters['parent_comment_id'] == 101
              ? pageJson([reply], next: paged, after: paged ? 102 : null)
              : pageJson([parent]),
        );
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reply-101')));
      await tester.pumpAndSettle();
      final counter = find.descendant(
        of: find.byKey(const ValueKey('reply-101')),
        matching: find.byType(Text),
      );
      expect(tester.widget<Text>(counter).data, '${paged ? 4 : 1}');
      await tester.tap(find.byTooltip('Xóa bình luận'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa'));
      await tester.pump();
      expect(tester.widget<Text>(counter).data, '${paged ? 4 : 1}');
      deletion.complete(response(200, null));
      await tester.pumpAndSettle();
      expect(find.text('Phản hồi sẽ xóa'), findsNothing);
      expect(tester.widget<Text>(counter).data, '${paged ? 3 : 0}');
    });
  }

  testWidgets(
    'A complete reply list excludes deleted placeholders from count',
    (tester) async {
      adapter.respond = (r) async => response(
        200,
        pageJson(
          r.queryParameters['parent_comment_id'] == 101
              ? [
                  {'comment_id': 102, 'deleted': true},
                ]
              : [
                  {
                    'comment_id': 101,
                    'content': 'Bình luận cha',
                    'reply_count': 1,
                    'author': {'user_id': 8, 'full_name': 'Bạn cùng lớp'},
                  },
                ],
        ),
      );
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reply-101')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reply-101')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'A timed-out inline reply keeps its draft and checking uses its thread only',
    (tester) async {
      final parent = {
        'comment_id': 101,
        'content': 'Bình luận cha',
        'author': {'user_id': 8, 'full_name': 'Bạn cùng lớp'},
      };
      adapter.respond = (r) async {
        if (r.path == 'users/8/relationship-stats') {
          return response(200, {
            'user_id': 8,
            'relationship_with_me': {'blocked': false},
          });
        }
        if (r.method == 'POST') {
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return response(
          200,
          pageJson(
            r.queryParameters['parent_comment_id'] == 101 ? [] : [parent],
          ),
        );
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reply-101')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Giữ nháp phản hồi');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa xác nhận được'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('replies-101')),
          matching: find.byKey(const ValueKey('pending-comment')),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Tải lại để kiểm tra'));
      await tester.pumpAndSettle();
      expect(adapter.requests.last.queryParameters['parent_comment_id'], 101);
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
      expect(
        (await dependencies.drafts.read(
          userId: '7',
          name: 'comment/10/101',
        ))!['uncertain'],
        true,
      );
    },
  );

  testWidgets(
    'Opening reaction totals without counts never toggles a reaction',
    (tester) async {
      await tester.pumpWidget(likeCard());
      await tester.tap(find.byTooltip('Xem lượt cảm xúc'));
      await tester.pumpAndSettle();
      expect(find.text('Tổng cộng 2 lượt cảm xúc'), findsOneWidget);
      expect(find.textContaining('Chưa có số liệu'), findsOneWidget);
      expect(adapter.requests, isEmpty);
    },
  );
  for (final (label, type) in [('Yêu thích', 'LOVE'), ('Wow', 'WOW')]) {
    testWidgets('Long press sends $type once', (tester) async {
      Post? saved;
      adapter.respond = (r) async => r.method == 'GET'
          ? response(200, postJson())
          : response(200, {
              'my_reaction': type,
              'total_count': 3,
              'reaction_counts': {'LIKE': 1, 'LOVE': 1, 'WOW': 1},
            });
      await tester.pumpWidget(likeCard(changed: (p) => saved = p));
      await tester.longPress(find.byTooltip('Thích'));
      await tester.pumpAndSettle();
      expect(find.text(label), findsNothing);
      await tester.tap(find.byKey(ValueKey('pick-$type')));
      await tester.pumpAndSettle();
      expect(
        adapter.requests
            .where((r) => r.method == 'POST')
            .single
            .data['reaction_type'],
        type,
      );
      expect(saved?.reaction, type);
      expect(saved?.reactionCounts['WOW'], 1);
      await tester.tap(find.byTooltip('Xem lượt cảm xúc'));
      await tester.pumpAndSettle();
      expect(find.text('Tổng cộng 3 lượt cảm xúc'), findsOneWidget);
      for (final key in ['LIKE', 'LOVE', 'WOW']) {
        expect(
          tester.widget<Text>(find.byKey(ValueKey('count-$key'))).data,
          '1',
        );
      }
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    });
  }
  testWidgets(
    'Like is immediate during slow GET, blocks repeats and uses server count',
    (tester) async {
      final get = Completer<ResponseBody>();
      final write = Completer<ResponseBody>();
      Post? saved;
      adapter.respond = (r) => r.method == 'GET' ? get.future : write.future;
      await tester.pumpWidget(likeCard(changed: (p) => saved = p));
      await tester.tap(find.byTooltip('Thích'));
      await tester.pump();
      expect(find.byTooltip('Đã thích'), findsOneWidget);
      expect(likeCount('3'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(saved, isNull);
      await tester.tap(find.byTooltip('Đã thích'), warnIfMissed: false);
      await tester.pump();
      // Dio can still be scheduling its first request at this frame.
      expect(adapter.requests.length, lessThanOrEqualTo(1));
      get.complete(response(200, postJson()));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Đã thích'), findsOneWidget);
      expect(saved, isNull);
      write.complete(response(200, {'my_reaction': 'LIKE', 'total_count': 8}));
      await tester.pumpAndSettle();
      expect(likeCount('8'), findsOneWidget);
      expect(saved!.reactCount, 8);
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
      expect(adapter.requests.where((r) => r.method == 'GET'), hasLength(1));
    },
  );

  testWidgets('Unlike is immediate and a rejected toggle rolls back', (
    tester,
  ) async {
    final write = Completer<ResponseBody>();
    final original = Post.fromJson({
      ...postJson(),
      'my_reaction': 'LIKE',
      'react_count': 2,
    });
    adapter.respond = (r) async =>
        r.method == 'GET' ? response(200, original.toJson()) : write.future;
    await tester.pumpWidget(likeCard(post: original));
    await tester.tap(find.byTooltip('Đã thích'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Thích'), findsOneWidget);
    expect(likeCount('1'), findsOneWidget);
    write.complete(response(400, null));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Đã thích'), findsOneWidget);
    expect(likeCount('2'), findsOneWidget);
  });

  testWidgets(
    'Like timeout only reads on checking, even after a failed check',
    (tester) async {
      var rejectRead = false;
      adapter.respond = (r) async {
        if (r.method == 'POST' || rejectRead) {
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return response(200, postJson());
      };
      await tester.pumpWidget(likeCard());
      await tester.tap(find.byTooltip('Thích'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Kiểm tra lượt thích'), findsOneWidget);
      rejectRead = true;
      await tester.tap(find.byTooltip('Kiểm tra lượt thích'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Kiểm tra lượt thích'), findsOneWidget);
      rejectRead = false;
      await tester.tap(find.byTooltip('Kiểm tra lượt thích'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Thích'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    },
  );

  testWidgets('Offline Like keeps its state and sends nothing', (tester) async {
    connection.change(ConnectionStatus.offline);
    await tester.pumpWidget(likeCard());
    await tester.tap(find.byTooltip('Thích'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Thích'), findsOneWidget);
    expect(likeCount('2'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets(
    'Late Like read cannot toggle a different post after a card is reused',
    (tester) async {
      final read = Completer<ResponseBody>();
      final changes = <Post>[];
      adapter.respond = (_) => read.future;
      await tester.pumpWidget(likeCard(changed: changes.add));
      await tester.tap(find.byTooltip('Thích'));
      await tester.pump();
      await tester.pumpWidget(
        likeCard(post: Post.fromJson(postJson(11)), changed: changes.add),
      );
      read.complete(response(200, postJson()));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(find.byTooltip('Thích'), findsOneWidget);
      expect(likeCount('2'), findsOneWidget);
    },
  );

  testWidgets(
    'Comment appears while POST waits; confirmed ID replaces it without duplicates',
    (tester) async {
      final write = Completer<ResponseBody>();
      var sent = false;
      final comment = {
        'comment_id': 41,
        'content': 'Bình luận nhanh',
        'author': {'user_id': 7, 'full_name': 'Sinh viên'},
      };
      adapter.respond = (r) async {
        if (r.method == 'POST') {
          sent = true;
          return write.future;
        }
        return response(200, pageJson(sent ? [comment] : []));
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Bình luận nhanh');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pending-comment')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('pending-comment')),
          matching: find.text('Bình luận nhanh'),
        ),
        findsOneWidget,
      );
      expect(find.text('Đã gửi bình luận.'), findsNothing);
      expect(
        (await dependencies.drafts.read(
          userId: '7',
          name: 'comment/10/root',
        ))!['content'],
        'Bình luận nhanh',
      );
      write.complete(response(200, comment));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pending-comment')), findsNothing);
      expect(find.text('Bình luận nhanh'), findsOneWidget);
      expect(find.text('Đã gửi bình luận.'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    },
  );

  testWidgets('unblocking never sends a blocked comment draft', (tester) async {
    var blocked = true;
    adapter.respond = (r) async => r.path == 'users/543/relationship-stats'
        ? response(200, {
            'user_id': 543,
            'relationship_with_me': {'blocked': blocked},
          })
        : response(200, pageJson([]));
    Future<void> open() async {
      await tester.pumpWidget(
        host(const CommentsScreen(postId: 10, postAuthorId: 543)),
      );
      await tester.pumpAndSettle();
    }

    await open();
    await tester.enterText(find.byType(TextField), 'Giữ nháp');
    await tester.tap(find.byTooltip('Gửi bình luận'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không thể bình luận lúc này'), findsOneWidget);
    blocked = false;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await open();
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Giữ nháp'), findsOneWidget);
    expect(find.byKey(const ValueKey('pending-comment')), findsNothing);
    expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets(
    'Rejected comment keeps text and failed card; editing removes stale preview',
    (tester) async {
      adapter.respond = (r) async => r.method == 'POST'
          ? response(400, null)
          : response(200, pageJson([]));
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Giữ nội dung');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.text('Gửi thất bại'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Giữ nội dung',
      );
      expect(find.text('Đã gửi bình luận.'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Đã sửa');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pending-comment')), findsNothing);
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    },
  );

  testWidgets(
    'Unknown comment survives reopening without replay and stays distinct from server results',
    (tester) async {
      adapter.respond = (r) async {
        if (r.method == 'POST') {
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return response(200, pageJson([]));
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Chưa rõ kết quả');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa xác nhận được'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      expect(find.text('Chưa xác nhận được'), findsOneWidget);
      expect(find.byKey(const ValueKey('pending-comment')), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    },
  );

  testWidgets(
    'Confirmed comment remains visible if refresh loses the network',
    (tester) async {
      var sent = false;
      adapter.respond = (r) async {
        if (r.method == 'POST') {
          sent = true;
          return response(200, {
            'comment_id': 42,
            'content': 'Đã lưu ở server',
            'author': {'user_id': 7, 'full_name': 'Sinh viên'},
          });
        }
        if (sent) {
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return response(200, pageJson([]));
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Đã lưu ở server');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.text('Đã lưu ở server'), findsOneWidget);
      expect(find.byKey(const ValueKey('pending-comment')), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets(
    'Cached home remains visible after offline refresh on small screen',
    (tester) async {
      small(tester);
      final item = FeedItem.fromJson({
        'feed_id': 10,
        'target_type': 'POST',
        'target_id': 10,
        'action_type': 'CREATED_POST',
        'actor': {'user_id': 7, 'full_name': 'Sinh viên'},
        'content': postJson(),
        'created_at': '2026-11-04T00:00:00Z',
      });
      await dependencies.cache.write(
        userId: '7',
        resource: 'feed/home-v1',
        data: [item.toJson()],
      );
      connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(
        host(
          Scaffold(
            appBar: AppBar(title: const Text('SQB')),
            body: const FeedScreen(),
          ),
          scale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Xin chào 👋'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Xin chào 👋'), findsOneWidget);
      expect(adapter.requests, isEmpty);
      await tester.scrollUntilVisible(
        find.text('Thử lại'),
        -180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Xin chào 👋'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Xin chào 👋'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Cached like reconciles a previously accepted write without toggling it off',
    (tester) async {
      adapter.respond = (_) async => response(200, {
        ...postJson(),
        'my_reaction': 'LIKE',
        'react_count': 3,
      });
      Post? result;
      await tester.pumpWidget(
        host(
          Scaffold(
            body: PostCard(
              post: Post.fromJson(postJson()),
              repository: PostsRepository(dependencies.api),
              onChanged: (p) => result = p,
              onUnavailable: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Thích'));
      await tester.pumpAndSettle();
      expect(result!.liked, isTrue);
      expect(adapter.requests.length, 1);
      expect(adapter.requests.single.method, 'GET');
      expect(find.byTooltip('Đã thích'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Composer validates before offline, keeps text and fits large font/keyboard',
    (tester) async {
      small(tester);
      connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(
        host(const PostComposerScreen(), scale: 1.4, keyboard: 220),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chọn video'), findsNothing);
      expect(find.text('Quay video'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Đăng bài'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.widgetWithText(FilledButton, 'Đăng bài')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng bài'));
      await tester.pumpAndSettle();
      expect(
        find.text('Nhập nội dung hoặc chọn ảnh, video cho bài viết.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byType(TextField), 'Bản nháp tiếng Việt 👋');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Đăng bài'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.widgetWithText(FilledButton, 'Đăng bài')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng bài'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Không thể kết nối mạng. Vui lòng kiểm tra kết nối và thử lại.',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Bản nháp tiếng Việt 👋'), findsOneWidget);
      expect(adapter.requests, isEmpty);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Comments preserve offline draft and show validation with keyboard/large font',
    (tester) async {
      small(tester);
      connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(
        host(const CommentsScreen(postId: 10), scale: 1.4, keyboard: 220),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập đầy đủ thông tin.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Bình luận chưa gửi');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(adapter.requests, isEmpty);
      expect(find.text('Bình luận chưa gửi'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Comment acknowledged once; newest server page appears and draft clears',
    (tester) async {
      var sent = false;
      final comment = {
        'comment_id': 4,
        'content': 'Ý kiến mới',
        'author': {'user_id': 7, 'full_name': 'Sinh viên'},
      };
      adapter.respond = (r) async {
        if (r.method == 'POST') {
          sent = true;
          return response(200, comment);
        }
        return response(200, pageJson(sent ? [comment] : []));
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ý kiến mới');
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      expect(adapter.requests.where((r) => r.method == 'POST').length, 1);
      expect(find.text('Ý kiến mới'), findsOneWidget);
      expect(find.text('Đã gửi bình luận.'), findsOneWidget);
      expect(
        (await dependencies.drafts.read(
          userId: '7',
          name: 'comment/10/root',
        ))!['content'],
        '',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Reporting offline does not send or leave a false unknown-result lock',
    (tester) async {
      connection.change(ConnectionStatus.offline);
      await tester.pumpWidget(
        host(const ReportPostScreen(postId: 10), keyboard: 260),
      );
      expect(
        tester.getBottomLeft(find.text('Gửi báo cáo')).dy,
        lessThanOrEqualTo(340),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gửi báo cáo'));
      await tester.pumpAndSettle();
      expect(adapter.requests, isEmpty);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Gửi báo cáo'),
      );
      expect(button.onPressed, isNotNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'A lost comment response with emotes can be reviewed and closed without sending twice',
    (tester) async {
      var sent = false;
      final comment = {
        'comment_id': 4,
        'content': 'Chào 😊 https://example.com/a',
        'author': {'user_id': 7, 'full_name': 'Sinh viên'},
        'created_at': '2026-11-17T10:00:00Z',
      };
      adapter.respond = (r) async {
        if (r.method == 'POST') {
          sent = true;
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return response(200, pageJson(sent ? [comment] : []));
      };
      await tester.pumpWidget(host(const CommentsScreen(postId: 10)));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Chào :) https://example.com/a',
      );
      await tester.tap(find.byTooltip('Gửi bình luận'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tải lại để kiểm tra'));
      await tester.pumpAndSettle();
      expect(find.text('Đã thấy bình luận, đóng bản nháp'), findsOneWidget);
      await tester.tap(find.text('Đã thấy bình luận, đóng bản nháp'));
      await tester.pumpAndSettle();
      expect(
        (await dependencies.drafts.read(
          userId: '7',
          name: 'comment/10/root',
        ))?['content'],
        '',
      );
      expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
