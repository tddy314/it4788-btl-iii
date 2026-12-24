import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/theme/appearance_controller.dart';
import 'package:it4788_btl/app/theme/feed_background.dart';
import 'package:it4788_btl/features/settings/presentation/background_settings.dart';

import '../support/fakes.dart';

class _BrokenStore extends MemoryStore {
  @override
  Future<void> write(String key, String value) async =>
      throw StateError('full');
}

void main() {
  test(
    'background is private to account and survives restart and toggle',
    () async {
      final store = MemoryStore();
      final appearance = AppearanceController(store);
      final first = appearance.backgroundFor('a');
      await first.ready;
      expect(first.enabled, isTrue);
      expect(await first.save(true, FeedBackground.forest), isTrue);
      final other = appearance.backgroundFor('b');
      await other.ready;
      expect(other.enabled, isTrue);
      expect(other.choice, FeedBackground.glass);
      appearance.dispose();
      final restored = FeedBackgroundController(() => store, 'a');
      await restored.ready;
      expect(restored.enabled, isTrue);
      expect(restored.choice, FeedBackground.forest);
      await restored.save(false, restored.choice);
      final off = FeedBackgroundController(() => store, 'a');
      await off.ready;
      expect(off.enabled, isFalse);
      expect(off.choice, FeedBackground.forest);
      restored.dispose();
      off.dispose();
    },
  );

  test('failed write keeps default glass', () async {
    final bg = FeedBackgroundController(_BrokenStore.new, 'a');
    await bg.ready;
    expect(await bg.save(false, FeedBackground.glass), isFalse);
    expect(bg.enabled, isTrue);
    bg.dispose();
  });

  testWidgets('switch and thumbnails control the banner', (tester) async {
    final bg = FeedBackgroundController(MemoryStore.new, 'a');
    await bg.ready;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: Column(children: [BackgroundSettings(bg), FeedBanner(bg)]),
          ),
        ),
      ),
    );
    final banner = find.descendant(
      of: find.byType(FeedBanner),
      matching: find.byType(Image),
    );
    expect(
      tester.widget<Image>(banner).image,
      AssetImage(FeedBackground.glass.asset),
    );
    await tester.pumpAndSettle();
    for (final item in FeedBackground.values) {
      await tester.tap(find.text(item.label));
      await tester.pumpAndSettle();
      expect(tester.widget<Image>(banner).image, AssetImage(item.asset));
    }
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    bg.dispose();
  });
}
