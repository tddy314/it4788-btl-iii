import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app.dart';
import 'package:it4788_btl/app/app_dependencies.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/core/config/app_config.dart';
import 'package:it4788_btl/core/network/api_client.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/core/storage/json_cache.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:it4788_btl/core/widgets/app_button.dart';

import 'support/fakes.dart';

void main() {
  late AppDependencies dependencies;
  late FakeConnection connection;
  setUp(() {
    final config = AppConfig();
    final session = SessionStore(MemoryStore());
    connection = FakeConnection();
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
        dio: Dio(),
      ),
    );
  });
  tearDown(() => dependencies.dispose());

  testWidgets('Signed out users cannot enter the shell; locale is Vietnamese', (
    tester,
  ) async {
    await tester.pumpWidget(SqbApp(dependencies: dependencies));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    final context = tester.element(find.text('Đăng nhập'));
    expect(Localizations.localeOf(context).languageCode, 'vi');
    Navigator.of(context).pushNamed('/protected');
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsNothing);
  });

  testWidgets(
    'Session changes reset protected routes; offline keeps shell open',
    (tester) async {
      await dependencies.session.save(
        const SessionTokens(
          userId: 'a',
          accessToken: 'access',
          refreshToken: 'refresh',
        ),
      );
      await tester.pumpWidget(
        SqbApp(
          dependencies: dependencies,
          tabBuilders: {AppTab.feed: (_) => const Text('Nội dung đã lưu')},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nội dung đã lưu'), findsOneWidget);
      connection.change(ConnectionStatus.offline);
      await tester.pumpAndSettle();
      expect(find.textContaining('Không có kết nối mạng'), findsOneWidget);
      expect(find.text('Nội dung đã lưu'), findsOneWidget);
      expect(dependencies.session.hasSession, isTrue);
      await dependencies.session.clear();
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsNothing);
      expect(find.text('Đăng nhập'), findsOneWidget);
    },
  );

  testWidgets('Busy button cannot submit a second time', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppButton(
            label: 'Gửi',
            isLoading: true,
            onPressed: () => calls++,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(FilledButton));
    expect(calls, 0);
  });

  testWidgets('One bar remains on pushed pages and switches back to a tab', (
    tester,
  ) async {
    await dependencies.session.save(
      const SessionTokens(userId: '7', accessToken: 'a', refreshToken: 'r'),
    );
    await tester.pumpWidget(
      SqbApp(
        dependencies: dependencies,
        tabBuilders: {
          AppTab.feed: (context) => TextButton(
            onPressed: () => Navigator.of(context).pushNamed('/detail'),
            child: const Text('Mở bài'),
          ),
          AppTab.profile: (_) => const Text('Hồ sơ của tôi'),
        },
        protectedRoutes: {
          '/detail': (context) => Scaffold(
            appBar: AppBar(title: const Text('Chi tiết')),
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('Phản hồi')),
                ),
              ),
              child: const Text('Mở phản hồi'),
            ),
          ),
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở bài'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('Mở phản hồi'));
    await tester.pumpAndSettle();
    expect(find.text('Phản hồi'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.byTooltip('Cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ của tôi'), findsOneWidget);
    expect(find.text('Phản hồi'), findsNothing);
    expect(find.text('Chi tiết'), findsNothing);
    await dependencies.session.clear();
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bar respects a page that blocks leaving, including its dialog', (
    tester,
  ) async {
    await dependencies.session.save(
      const SessionTokens(userId: '7', accessToken: 'a', refreshToken: 'r'),
    );
    await tester.pumpWidget(
      SqbApp(
        dependencies: dependencies,
        tabBuilders: {
          AppTab.feed: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, _) {
                    if (!didPop) {
                      showDialog<void>(
                        context: context,
                        builder: (_) =>
                            const AlertDialog(title: Text('Đang gửi')),
                      );
                    }
                  },
                  child: const Scaffold(body: Text('Nội dung đang gửi')),
                ),
              ),
            ),
            child: const Text('Mở soạn'),
          ),
          AppTab.profile: (_) => const Text('Hồ sơ'),
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở soạn'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('Đang gửi'), findsOneWidget);
    expect(find.text('Hồ sơ'), findsNothing);
    await tester.tapAt(const Offset(10, 100));
    await tester.pumpAndSettle();
    expect(find.text('Nội dung đang gửi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Compose from a child route has a working Navigator and keeps the bar',
    (tester) async {
      await dependencies.session.save(
        const SessionTokens(userId: '7', accessToken: 'a', refreshToken: 'r'),
      );
      await tester.pumpWidget(
        SqbApp(
          dependencies: dependencies,
          onComposePost: (context) => showModalBottomSheet<void>(
            context: context,
            builder: (_) =>
                const SizedBox(height: 120, child: Text('Soạn bài')),
          ),
          tabBuilders: {
            AppTab.feed: (context) => TextButton(
              onPressed: () => Navigator.of(context).pushNamed('/detail'),
              child: const Text('Mở bài'),
            ),
          },
          protectedRoutes: {
            '/detail': (_) => const Scaffold(body: Text('Bài chi tiết')),
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở bài'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tạo bài viết'));
      await tester.pumpAndSettle();
      expect(find.text('Soạn bài'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Bài chi tiết'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
