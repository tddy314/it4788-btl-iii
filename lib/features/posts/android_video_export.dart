import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';

/// Native export returns null for an already compatible MP4.
class AndroidVideoExport {
  static const _channel = MethodChannel('sqb.post_video');
  String? _id;
  Future<void> cancel() async {
    final id = _id;
    if (id == null) return;
    try {
      await _channel.invokeMethod<void>('cancel', {'id': id});
    } on PlatformException {
      /* Engine teardown also cancels the worker. */
    }
  }

  Future<T> run<T>(
    String source,
    Future<T> Function(String path) consume,
    void Function(double?) progress,
  ) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    _id = id;
    progress(null);
    bool querying = false;
    final timer = Timer.periodic(const Duration(milliseconds: 350), (_) async {
      if (querying || _id != id) return;
      querying = true;
      try {
        final value = await _channel.invokeMethod<int>('progress', {'id': id});
        if (_id == id && value != null) {
          progress(value.clamp(0, 100) / 100);
        }
      } on PlatformException {
        /* Progress may be unavailable for some codecs. */
      } finally {
        querying = false;
      }
    });
    try {
      final output = await _channel
          .invokeMethod<String>('exportMP4', {'id': id, 'path': source})
          .timeout(const Duration(minutes: 3));
      timer.cancel();
      if (output == null) return await consume(source);
      final file = File(output);
      final cache = await getTemporaryDirectory();
      if (source == output ||
          file.parent.path != cache.path ||
          !file.uri.pathSegments.last.startsWith('sqb-export-')) {
        throw AppFailure.invalidData;
      }
      try {
        progress(1);
        return await consume(output);
      } finally {
        try {
          await file.delete();
        } on FileSystemException {
          /* Cache may already have been cleared. */
        }
      }
    } on TimeoutException {
      await cancel();
      throw const AppFailure(
        FailureKind.timeout,
        'Chuyển video mất quá lâu. Hãy chọn video có độ phân giải thấp hơn.',
      );
    } on PlatformException catch (e) {
      throw AppFailure(FailureKind.rejected, switch (e.code) {
        'duration' => 'Video phải dài từ 1 đến 10 giây.',
        'size' => 'Video sau khi nén vẫn vượt 10 MB. Hãy chọn video ngắn hơn.',
        'cancelled' => 'Đã hủy chuyển video.',
        'busy' => 'Một video khác đang được xử lý.',
        _ => 'Máy không chuyển được video này. Hãy chọn MP4 dùng H.264 hoặc thử tệp khác.',
      });
    } finally {
      timer.cancel();
      _id = null;
    }
  }
}
