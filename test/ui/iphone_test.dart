import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/features/notifications/push/push_config.dart';
import 'package:it4788_btl/features/posts/picker_recovery.dart';

import '../support/fakes.dart';

void main() {
  test('iPhone skips Android picker records and push registration', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final memory = MemoryStore();
    final recovery = PickerRecovery(DraftStore(memory));
    expect(await recovery.begin('A', null), isNull);
    expect(await recovery.pending('A'), isNull);
    expect(memory.values, isEmpty);
    expect(PushConfig.configured, isFalse);
  });

  for (final phone in [
    (name: 'XR', size: const Size(414, 896), top: 44.0),
    (name: '14 Pro Max', size: const Size(430, 932), top: 59.0),
  ]) {
    testWidgets(
      'iPhone ${phone.name} keeps the six tabs and composer inside safe areas',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = phone.size;
        final insets = FakeViewPadding(top: phone.top, bottom: 34);
        tester.view.viewPadding = insets;
        tester.view.padding = insets;
        addTearDown(tester.view.reset);
        final key = GlobalKey<NavigatorState>();
        var opened = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            navigatorKey: key,
            builder: (_, child) => AppShell(
              navigator: child,
              navigatorKey: key,
              onComposePost: (_) async {
                opened = true;
              },
              builders: {
                AppTab.feed: (_) => const Align(
                  alignment: Alignment.topCenter,
                  child: Text('SQB'),
                ),
                AppTab.profile: (_) => const Align(
                  alignment: Alignment.topCenter,
                  child: Text('Hồ sơ'),
                ),
              },
            ),
            home: const AppShellHome(),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('SQB')).dy,
          greaterThanOrEqualTo(phone.top),
        );
        final destinations = find.byType(NavigationDestination);
        expect(destinations, findsNWidgets(6));
        for (final target in [
          for (var i = 0; i < 6; i++) destinations.at(i),
          find.byTooltip('Tạo bài viết'),
        ]) {
          final rect = tester.getRect(target);
          expect(rect.bottom, lessThanOrEqualTo(phone.size.height - 34));
          expect(rect.width, greaterThanOrEqualTo(44));
          expect(rect.height, greaterThanOrEqualTo(44));
        }
        await tester.tap(destinations.last);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Hồ sơ')).dy,
          greaterThanOrEqualTo(phone.top),
        );
        await tester.tap(find.byTooltip('Tạo bài viết'));
        await tester.pumpAndSettle();
        expect(opened, isTrue);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
