import 'package:it4788_btl/app/theme/appearance_controller.dart';
import 'package:it4788_btl/app/theme/feed_background.dart';

import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_dependencies.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/config/app_config.dart';
import 'package:it4788_btl/core/network/api_client.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/core/storage/json_cache.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:it4788_btl/features/auth/auth_controller.dart';
import 'package:it4788_btl/features/auth/auth_repository.dart';
import 'package:it4788_btl/features/auth/device_identity.dart';
import 'package:it4788_btl/features/auth/login_screen.dart';
import 'package:it4788_btl/features/feed/feed_screen.dart';
import 'package:it4788_btl/features/posts/post_card.dart';
import 'package:it4788_btl/features/posts/post_models.dart';
import 'package:it4788_btl/features/posts/posts_repository.dart';
import 'package:it4788_btl/features/posts/comment_row.dart';
import 'package:it4788_btl/features/posts/post_composer_sheet.dart';

import '../support/fakes.dart';
import '../features/auth/auth_test.dart' show AuthAdapter, response;
import '../features/posts/posts_test.dart' show pageJson, testSession;

class _Probe extends StatefulWidget {
  const _Probe({super.key});
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  int value = 0, builds = 0;
  @override
  Widget build(BuildContext context) {
    builds++;
    return Center(
      child: TextButton(
        onPressed: () => setState(() => value++),
        child: Text('Giá trị $value'),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('SQB_CAPTURE_DESIGN');
  setUpAll(() async {
    if (!capture) return;
    final loader = FontLoader('Roboto');
    for (final path in ['assets/fonts/Inter.ttf']) {
      loader.addFont(
        File(path).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await loader.load();
    final fallback = FontLoader('Ahem');
    fallback.addFont(
      File('assets/fonts/Inter.ttf')
          .readAsBytes()
          .then((bytes) => ByteData.sublistView(bytes)),
    );
    await fallback.load();
    final numbers = FontLoader('BodoniModa');
    numbers.addFont(
      File('assets/fonts/BodoniModa-Italic.ttf')
          .readAsBytes()
          .then((bytes) => ByteData.sublistView(bytes)),
    );
    await numbers.load();
    final inter = FontLoader('Inter');
    inter.addFont(
      File('assets/fonts/Inter.ttf')
          .readAsBytes()
          .then((bytes) => ByteData.sublistView(bytes)),
    );
    await inter.load();
    final configFile = File('.dart_tool/package_config.json');
    final config =
        jsonDecode(await configFile.readAsString()) as Map<String, dynamic>;
    final flutter = (config['packages'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((p) => p['name'] == 'flutter');
    final sdk = Directory.fromUri(
      configFile.absolute.uri.resolve(flutter['rootUri'] as String),
    ).parent.parent.path;
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
          .readAsBytes()
          .then((bytes) => ByteData.sublistView(bytes)),
    );
    await icons.load();
  });
  void size(WidgetTester tester, {Size value = const Size(390, 844)}) {
    tester.view.physicalSize = value;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> snapshot(WidgetTester tester, String name) async {
    if (!capture) return;
    await tester.pump();
    final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('preview')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('.dart_tool/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets(
    'Tab switch preserves state, avoids rebuilding cached pages, and disables hidden tickers',
    (tester) async {
      final probe = GlobalKey<_ProbeState>();
      var builds = 0;
      final builders = <AppTab, WidgetBuilder>{
        AppTab.feed: (_) {
          builds++;
          return _Probe(key: probe);
        },
        AppTab.questionBank: (_) => const Center(child: Text('Kho câu hỏi')),
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AppShell(builders: builders),
        ),
      );
      await tester.tap(find.text('Giá trị 0'));
      await tester.pumpAndSettle();
      final pageBuilds = probe.currentState!.builds;
      await tester.tap(find.byIcon(Icons.menu_book_outlined));
      await tester.pumpAndSettle();
      expect(builds, 1);
      expect(probe.currentState!.builds, pageBuilds);
      expect(TickerMode.valuesOf(probe.currentContext!).enabled, isFalse);
      await tester.tap(find.byIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Giá trị 1'), findsOneWidget);
      expect(builds, 1);
    },
  );

  testWidgets(
    'Root swipes follow the six visible destinations and stop at both ends',
    (tester) async {
      size(tester);
      final key = GlobalKey<NavigatorState>();
      const order = [
        AppTab.feed,
        AppTab.questionBank,
        AppTab.friends,
        AppTab.notifications,
        AppTab.messages,
        AppTab.profile,
      ];
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: key,
          builder: (_, child) => AppShell(
            navigatorKey: key,
            navigator: child,
            builders: {
              for (final tab in order)
                tab: (context) => Center(child: Text(tab.name)),
            },
          ),
          home: const AppShellHome(),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> swipe(double x, AppTab expected) async {
        await tester.dragFrom(const Offset(190, 350), Offset(x, 0));
        await tester.pumpAndSettle();
        expect(find.text(expected.name).hitTestable(), findsOneWidget);
      }

      await swipe(155, order.first);
      for (final tab in order.skip(1)) {
        await swipe(-155, tab);
      }
      await swipe(-155, order.last);
      for (final tab in order.reversed.skip(1)) {
        await swipe(155, tab);
      }
      await tester.dragFrom(const Offset(190, 350), const Offset(-10, -220));
      await tester.pumpAndSettle();
      expect(find.text('feed').hitTestable(), findsOneWidget);
      key.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Center(child: Text('Detail'))),
        ),
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(190, 350), const Offset(-160, 0));
      await tester.pumpAndSettle();
      expect(find.text('Detail'), findsOneWidget);
      key.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('feed').hitTestable(), findsOneWidget);
    },
  );
  testWidgets(
    'Horizontal lists keep their own drag and root bank paging does not trap swipes',
    (tester) async {
      size(tester);
      final scroller = ScrollController();
      addTearDown(scroller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: AppShell(
            builders: {
              AppTab.feed: (_) => Column(
                children: [
                  SizedBox(
                    height: 100,
                    child: ListView(
                      controller: scroller,
                      scrollDirection: Axis.horizontal,
                      children: const [SizedBox(width: 1000)],
                    ),
                  ),
                  const Expanded(child: Center(child: Text('Feed'))),
                ],
              ),
              AppTab.questionBank: (_) => Builder(
                builder: (context) => DefaultTabController(
                  length: 2,
                  child: TabBarView(
                    physics: AppShell.nestedTabPhysics(context),
                    children: const [
                      Center(child: Text('Bank')),
                      Text('Practice'),
                    ],
                  ),
                ),
              ),
              AppTab.friends: (_) => const Center(child: Text('Friends')),
            },
          ),
        ),
      );
      await tester.drag(find.byType(ListView), const Offset(-170, 0));
      await tester.pumpAndSettle();
      expect(scroller.offset, greaterThan(0));
      await tester.drag(find.text('Feed'), const Offset(-160, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Bank'), const Offset(-160, 0));
      await tester.pumpAndSettle();
      expect(find.text('Friends').hitTestable(), findsOneWidget);
    },
  );
  testWidgets(
    'Navigation remains usable on small phone with 200 percent text',
    (tester) async {
      size(tester, value: const Size(320, 640));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: AppShell(
            builders: {
              for (final tab in AppTab.values)
                tab: (_) => const SizedBox.shrink(),
            },
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.people_outline));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  late AppDependencies d;
  late AuthAdapter adapter;
  setUp(() async {
    adapter = AuthAdapter();
    final session = SessionStore(MemoryStore());
    await session.save(testSession);
    final config = AppConfig();
    final connection = FakeConnection();
    d = AppDependencies(
      appearance: AppearanceController(MemoryStore()),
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
  tearDown(() => d.dispose());
  Widget host(Widget body, {bool dark = false}) => AppScope(
    dependencies: d,
    child: RepaintBoundary(
      key: const ValueKey('preview'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: body,
      ),
    ),
  );

  for (final dark in [true, false]) {
    testWidgets('Glass feed opens student games from the flame dark=$dark', (
      tester,
    ) async {
      size(tester);
      adapter.respond = (r) async => response(200, switch (r.path) {
        'users/me' => {'user_id': testSession.userId, 'role': 'STUDENT'},
        'games/check-in' => {
          'current_streak': 7,
          'today': '2026-12-24',
          'last_check_in_date': '2026-12-23',
          'has_checked_in_today': false,
        },
        _ => pageJson([]),
      });
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        AppScope(
          dependencies: d,
          child: RepaintBoundary(
            key: const ValueKey('preview'),
            child: MaterialApp(
              navigatorKey: key,
              debugShowCheckedModeBanner: false,
              theme: dark ? AppTheme.dark : AppTheme.light,
              builder: (context, child) => AppShell(
                navigator: child,
                navigatorKey: key,
                builders: {AppTab.feed: (_) => const FeedScreen()},
                onComposePost: (_) async {},
              ),
              home: const AppShellHome(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (capture) {
        final context = tester.element(find.byType(FeedScreen));
        await tester.runAsync(
          () => Future.wait([
            precacheImage(AssetImage(FeedBackground.glass.asset), context),
            precacheImage(const AssetImage('assets/games/art.png'), context),
            precacheImage(
              const ResizeImage(
                AssetImage('assets/games/streak.png'),
                width: 90,
              ),
              context,
            ),
            precacheImage(
              const ResizeImage(
                AssetImage('assets/games/streak.png'),
                width: 440,
              ),
              context,
            ),
          ]),
        );
        await tester.pumpAndSettle();
      }
      await snapshot(tester, dark ? 'games-home' : 'games-home-light');
      await tester.tap(find.byTooltip('Trò chơi'));
      await tester.pumpAndSettle();
      expect(find.text('Truy tìm AI'), findsOneWidget);
      expect(find.text('07'), findsOneWidget);
      final art = tester.getRect(find.byKey(const ValueKey('streak-art')));
      expect(
        art.top,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text('Xếp hạng')).dy),
      );
      expect(art.left, greaterThan(tester.getTopRight(find.text('07')).dx));
      expect(
        tester.getBottomLeft(find.byType(TabBar)).dy,
        lessThan(art.top + 1),
      );
      expect(
        tester.getBottomLeft(find.byType(Scrollable).first).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byTooltip('Tạo bài viết')).dy),
      );
      await snapshot(tester, dark ? 'games-explore' : 'games-explore-light');
    });
  }

  testWidgets('Compact feed controls stay reachable on a narrow phone', (
    tester,
  ) async {
    size(tester, value: const Size(320, 640));
    adapter.respond = (_) async => response(200, pageJson([]));
    await tester.pumpWidget(
      host(
        AppShell(
          builders: {
            AppTab.feed: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: const FeedScreen(),
            ),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Tìm bài viết').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Tùy chọn bảng tin').hitTestable(), findsOneWidget);
    expect(find.text('Bạn muốn chia sẻ điều gì?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Threads comments sheet shows inline replies with flat rows', (
    tester,
  ) async {
    size(tester);
    final post = Post(
      id: 10,
      content: 'Cùng trao đổi bộ câu hỏi ôn tập chương 3 nhé!',
      author: const PostAuthor(7, 'Nguyễn Minh Anh', ''),
      commentCount: 2,
      visibility: 'PUBLIC',
    );
    adapter.respond = (r) async => response(
      200,
      r.path != 'comments'
          ? post.toJson()
          : r.queryParameters['parent_comment_id'] == 101
          ? pageJson([
              {
                'comment_id': 103,
                'content':
                    'Mình nghĩ nên thêm ví dụ về vòng đời ứng dụng nữa nhé!',
                'author': {'user_id': 9, 'full_name': 'Trần Gia Hân'},
                'created_at': DateTime.now()
                    .subtract(const Duration(minutes: 4))
                    .toIso8601String(),
              },
            ])
          : pageJson([
              {
                'comment_id': 101,
                'content': 'Phần cache offline này hay quá! Nhóm mình cũng đang làm, cùng trao đổi nhé.',
                'author': {'user_id': 8, 'full_name': 'Lê Hoàng Nam'},
                'reply_count': 1,
                'created_at': DateTime.now()
                    .subtract(const Duration(minutes: 12))
                    .toIso8601String(),
              },
              {
                'comment_id': 102,
                'content': 'Mình đã bổ sung câu hỏi về xử lý mất mạng rồi nhé.',
                'author': {'user_id': 7, 'full_name': 'Nguyễn Minh Anh'},
                'created_at': DateTime.now()
                    .subtract(const Duration(minutes: 7))
                    .toIso8601String(),
              },
            ]),
    );
    await tester.pumpWidget(
      host(
        Scaffold(
          appBar: AppBar(title: const Text('SQB')),
          body: ListView(
            children: [
              PostCard(
                post: post,
                repository: PostsRepository(d.api),
                onChanged: (_) {},
                onUnavailable: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Bình luận'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reply-101')));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.byType(CommentRow), findsAtLeastNWidgets(2));
    expect(
      find.text('Mình nghĩ nên thêm ví dụ về vòng đời ứng dụng nữa nhé!'),
      findsOneWidget,
    );
    expect(find.text('Phản hồi'), findsWidgets);
    expect(find.text('Mới nhất'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await snapshot(tester, 'threads-comments');
  });

  testWidgets('Home design keeps cached content and composer usable', (
    tester,
  ) async {
    size(tester);
    final post = Post(
      id: 10,
      content: 'Mình vừa tổng hợp bộ câu hỏi ôn tập chương 3. Cùng trao đổi cách giải và góp ý để bộ câu hỏi của lớp tốt hơn nhé!',
      author: const PostAuthor(7, 'Nguyễn Minh Anh', ''),
      visibility: 'PUBLIC',
      subject: 'Phát triển ứng dụng đa nền tảng',
      reactCount: 12,
      commentCount: 4,
      createdAt: DateTime(2026, 12, 1, 9, 30),
    );
    final second = Post(
      id: 11,
      content: 'Có bạn nào đang ôn phần vòng đời ứng dụng không? Mình muốn trao đổi cách xử lý khi chuyển app xuống nền.',
      author: const PostAuthor(8, 'Trần Gia Hân', ''),
      reactCount: 6,
      commentCount: 3,
      visibility: 'PUBLIC',
      createdAt: DateTime(2026, 12, 1, 9, 10),
    );
    adapter.respond = (r) async => response(
      200,
      r.path.startsWith('posts/')
          ? (r.path.endsWith('/11') ? second : post).toJson()
          : pageJson([
              {
                'feed_id': 10,
                'target_id': 10,
                'target_type': 'POST',
                'action_type': 'CREATED_POST',
                'actor': post.author.toJson(),
                'created_at': post.createdAt!.toIso8601String(),
              },
              {
                'feed_id': 11,
                'target_id': 11,
                'target_type': 'POST',
                'action_type': 'CREATED_POST',
                'actor': second.author.toJson(),
                'created_at': second.createdAt!.toIso8601String(),
              },
            ]),
    );
    Widget home({bool dark = false}) => host(
      AppShell(
        builders: {AppTab.feed: (_) => const FeedScreen()},
        onComposePost: (context) async {
          await showPostComposer(context);
        },
      ),
      dark: dark,
    );
    await tester.pumpWidget(home());
    await tester.pumpAndSettle();
    expect(find.text('Bạn muốn chia sẻ điều gì?'), findsOneWidget);
    expect(find.text('Nguyễn Minh Anh'), findsOneWidget);
    expect(find.text('12 lượt thích'), findsNothing);
    expect(
      find.descendant(
        of: find.byTooltip('Bình luận').first,
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    final background = d.appearance.backgroundFor(testSession.userId);
    await background.ready;
    await background.save(false, FeedBackground.glass);
    await tester.pumpAndSettle();
    await snapshot(tester, 'redesign-home');
    expect(await background.save(true, FeedBackground.court), isTrue);
    await tester.pumpWidget(home(dark: true));
    await tester.pumpAndSettle();
    final banner = find.byType(FeedBanner);
    expect(
      tester.getRect(banner).contains(tester.getCenter(find.text('SQB'))),
      isTrue,
    );
    expect(find.byTooltip('Đoạn chat').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Tìm bài viết').hitTestable(), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(6));
    if (capture) {
      await tester.runAsync(
        () => precacheImage(
          AssetImage(FeedBackground.court.asset),
          tester.element(banner),
        ),
      );
      await tester.pumpAndSettle();
    }
    await snapshot(tester, 'sqb-v4-dark');
    await tester.tap(find.byTooltip('Tạo bài viết'));
    await tester.pumpAndSettle();
    await snapshot(tester, 'threads-composer');
    await tester.tap(find.byTooltip('Đóng trình soạn bài'));
    await tester.pumpAndSettle();
  });

  testWidgets('Login design remains scrollable with large text and keyboard', (
    tester,
  ) async {
    size(tester, value: const Size(320, 640));
    final auth = AuthController(
      repository: AuthRepository(
        api: d.api,
        device: DeviceIdentity(MemoryStore()),
      ),
      session: d.session,
    );
    await tester.pumpWidget(
      AppScope(
        dependencies: d,
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
              viewInsets: const EdgeInsets.only(bottom: 260),
            ),
            child: child!,
          ),
          home: LoginScreen(auth: auth),
        ),
      ),
    );
    expect(find.byType(FilledButton), findsOneWidget);
    expect(
      tester.getBottomLeft(find.byType(FilledButton)).dy,
      lessThanOrEqualTo(380),
    );
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    auth.dispose();
  });

  testWidgets('Login preview', (tester) async {
    size(tester);
    final auth = AuthController(
      repository: AuthRepository(
        api: d.api,
        device: DeviceIdentity(MemoryStore()),
      ),
      session: d.session,
    );
    await tester.pumpWidget(host(LoginScreen(auth: auth)));
    await tester.pumpAndSettle();
    await snapshot(tester, 'redesign-login');
    await tester.enterText(find.byType(TextFormField).last, 'MatKhauThu123');
    await tester.ensureVisible(find.text('Hiện mật khẩu'));
    await tester.tap(find.text('Hiện mật khẩu'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    auth.dispose();
  });

  testWidgets(
    'Photo attachments form a compact grid and still open the viewer',
    (tester) async {
      size(tester);
      const post = Post(
        id: 10,
        content: 'Tài liệu ôn tập',
        author: PostAuthor(7, 'Sinh viên', ''),
        media: [
          PostMedia(url: '', type: 'IMAGE'),
          PostMedia(url: '', type: 'IMAGE'),
          PostMedia(url: '', type: 'IMAGE'),
          PostMedia(url: '', type: 'IMAGE'),
        ],
      );
      await tester.pumpWidget(
        host(
          Scaffold(
            body: SingleChildScrollView(
              child: PostCard(
                post: post,
                repository: PostsRepository(d.api),
                onChanged: (_) {},
                onUnavailable: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsOneWidget);
      expect(tester.takeException(), isNull);
      final tiles = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(InkWell),
      );
      await tester.tap(tiles.at(2));
      await tester.pumpAndSettle();
      expect(find.text('3/4'), findsOneWidget);
    },
  );
}
