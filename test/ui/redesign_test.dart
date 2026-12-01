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
    final loader = FontLoader('Inter');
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
  Widget host(Widget body) => AppScope(
    dependencies: d,
    child: RepaintBoundary(
      key: const ValueKey('preview'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: body,
      ),
    ),
  );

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
    await tester.pumpWidget(
      host(
        AppShell(
          builders: {AppTab.feed: (_) => const FeedScreen()},
          onComposePost: (context) async {
            await showPostComposer(context);
          },
        ),
      ),
    );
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
    await snapshot(tester, 'redesign-home');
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
