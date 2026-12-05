import 'package:flutter/services.dart';

import '../../core/errors/app_failure.dart';
import 'lecturer_repository.dart';

/// Shared by exam and question-bank exports. Never pass SQB headers to browser.
abstract final class LecturerDocuments {
  static Future<void> open(Record result) async {
    final url = lecturerText(result['download_url']);
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw AppFailure.invalidData;
    }
    if (result['expires_at'] != null) {
      final expires = DateTime.tryParse(lecturerText(result['expires_at']));
      if (expires == null) {
        throw AppFailure.invalidData;
      }
      if (!expires.isAfter(DateTime.now())) {
        throw const AppFailure(
          FailureKind.rejected,
          'Liên kết tải đã hết hạn. Vui lòng xuất lại tài liệu.',
        );
      }
    }
    await const MethodChannel('sqb.lecturer_documents')
        .invokeMethod<void>('open', {'url': url});
  }
}
