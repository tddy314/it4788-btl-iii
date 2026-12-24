import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:it4788_btl/app/app.dart';
import 'package:it4788_btl/app/app_dependencies.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/core/config/app_config.dart';
import 'package:it4788_btl/core/network/api_client.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:it4788_btl/core/storage/json_cache.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/app/theme/appearance_controller.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/widgets/app_filter_chip.dart';

import '../support/fakes.dart';
import '../features/posts/posts_test.dart' show BrokenStore, testSession;
import '../features/auth/auth_test.dart' show AuthAdapter;

void main() {
  testWidgets('Changing appearance preserves the open route and input', (
    tester,
  ) async {
    final appearance = AppearanceController(MemoryStore());
    await appearance.setMode(ThemeMode.light);
    final session = SessionStore(MemoryStore());
    await session.save(testSession);
    final connection = FakeConnection();
    final config = AppConfig();
    final dependencies = AppDependencies(
      config: config,
      session: session,
      connection: connection,
      cache: JsonCache(MemoryStore()),
      drafts: DraftStore(MemoryStore()),
      appearance: appearance,
      api: ApiClient(
        config: config,
        session: session,
        connection: connection,
        dio: Dio()..httpClientAdapter = AuthAdapter(),
      ),
    );
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(
      SqbApp(
        dependencies: dependencies,
        tabBuilders: {
          AppTab.feed: (context) => Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pushNamed('/theme-probe'),
              child: const Text('Mở kiểm tra'),
            ),
          ),
        },
        protectedRoutes: {
          '/theme-probe': (_) => const Scaffold(body: TextField()),
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở kiểm tra'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Giữ nội dung');
    expect(await appearance.setMode(ThemeMode.dark), isTrue);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(TextField))).brightness,
      Brightness.dark,
    );
    expect(find.text('Giữ nội dung'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Mở kiểm tra'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('Appearance persists offline and survives a new controller', () async {
    final store = MemoryStore();
    final first = AppearanceController(store);
    await first.restore();
    expect(first.mode, ThemeMode.dark);
    expect(await first.setMode(ThemeMode.light), isTrue);
    first.dispose();
    final second = AppearanceController(store);
    await second.restore();
    expect(second.mode, ThemeMode.light);
    expect(await second.setMode(ThemeMode.dark), isTrue);
    second.dispose();
  });

  test('Storage failure leaves the previous appearance selected', () async {
    final appearance = AppearanceController(BrokenStore());
    expect(await appearance.setMode(ThemeMode.light), isFalse);
    expect(appearance.mode, ThemeMode.dark);
    expect(appearance.saving, isFalse);
    appearance.dispose();
  });

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets('Filter labels contrast in ${theme.brightness}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Row(
              children: [
                RepaintBoundary(
                  key: const ValueKey('selected-chip'),
                  child: AppFilterChip(
                    label: const Text('Đang chọn'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                ),
                AppFilterChip(
                  label: const Text('Chưa chọn'),
                  selected: false,
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      expect(
        DefaultTextStyle.of(tester.element(find.text('Đang chọn'))).style.color,
        theme.chipTheme.secondaryLabelStyle!.color,
      );
      expect(
        DefaultTextStyle.of(tester.element(find.text('Chưa chọn'))).style.color,
        theme.colorScheme.onSurface,
      );
      expect(
        theme.scaffoldBackgroundColor.computeLuminance(),
        theme.brightness == Brightness.dark ? lessThan(.05) : greaterThan(.9),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('selected-chip')),
      );
      final pixel = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final offset = ((image.height ~/ 2) * image.width + 8) * 4;
        final color = Color.fromARGB(
          bytes!.getUint8(offset + 3),
          bytes.getUint8(offset),
          bytes.getUint8(offset + 1),
          bytes.getUint8(offset + 2),
        );
        image.dispose();
        return color;
      });
      expect(pixel, theme.colorScheme.onSurface);
      expect(tester.takeException(), isNull);
    });
  }
}
