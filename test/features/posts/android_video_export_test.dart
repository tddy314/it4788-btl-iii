import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/core/errors/app_failure.dart';
import 'package:it4788_btl/features/posts/android_video_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('sqb.post_video');
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Compatible MP4 keeps its original path', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'exportMP4');
      expect((call.arguments as Map)['path'], 'original.mp4');
      return null;
    });
    expect(
      await AndroidVideoExport().run('original.mp4', (p) async => p, (_) {}),
      'original.mp4',
    );
  });

  test('Progress and cancellation address the same export', () async {
    final reported = Completer<void>();
    final pending = Completer<String?>();
    String? id;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'exportMP4') {
        id = (call.arguments as Map)['id'];
        return pending.future;
      }
      expect((call.arguments as Map)['id'], id);
      if (call.method == 'progress') return 40;
      expect(call.method, 'cancel');
      pending.completeError(PlatformException(code: 'cancelled'));
      return null;
    });
    final export = AndroidVideoExport();
    final progress = <double?>[];
    final result = export.run('input.mov', (_) async => fail('Cancelled'), (
      value,
    ) {
      progress.add(value);
      if (value != null && !reported.isCompleted) reported.complete();
    });
    final check = expectLater(
      result,
      throwsA(
        isA<AppFailure>().having((e) => e.message, 'message', contains('hủy')),
      ),
    );
    await reported.future.timeout(const Duration(seconds: 5));
    expect(progress, [null, .4]);
    await export.cancel();
    await check;
  });
}
