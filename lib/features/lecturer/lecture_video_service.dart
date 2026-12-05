import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/errors/app_failure.dart';
import 'lecturer_repository.dart';

/// Multipart contract dedicated to lecturer videos. A fresh GET decides which
/// parts need uploading after interruption. SQB credentials never go to R2.
class LectureVideoService {
  LectureVideoService(this.repository, {Dio? storage})
    : _storage =
          storage ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(minutes: 2),
              sendTimeout: const Duration(minutes: 5),
              followRedirects: false,
            ),
          );
  final LecturerRepository repository;
  final Dio _storage;
  Future<Record> upload({
    required String id,
    required File file,
    required String name,
    required void Function(double) progress,
  }) async {
    final size = await file.length();
    if (size <= 0 || size > 2 * 1024 * 1024 * 1024) {
      throw const AppFailure(
        FailureKind.rejected,
        'Video phải có dung lượng lớn hơn 0 và tối đa 2 GiB.',
      );
    }
    final handle = await file.open();
    late final List<int> header;
    try {
      header = await handle.read(16);
    } finally {
      await handle.close();
    }
    final mp4 =
        header.length >= 12 &&
        String.fromCharCodes(header.sublist(4, 8)) == 'ftyp';
    final webm =
        header.length >= 4 &&
        header[0] == 0x1a &&
        header[1] == 0x45 &&
        header[2] == 0xdf &&
        header[3] == 0xa3;
    if (!mp4 && !webm) {
      throw const AppFailure(
        FailureKind.rejected,
        'Chọn tệp MP4 hoặc WebM hợp lệ.',
      );
    }
    await repository.requireLecturer();
    final path = 'lecturer/medias/lecture-uploads/$id';
    Record? status;
    try {
      status = lecturerObject(await repository.read(path));
    } on AppFailure catch (e) {
      if (e.kind != FailureKind.notFound) rethrow;
    }
    status ??= lecturerObject(
      await repository.write(
        path,
        method: 'PUT',
        data: {
          'file_name': name,
          'content_type': mp4 ? 'video/mp4' : 'video/webm',
          'file_size': size,
        },
      ),
    );
    if (status['media'] != null) return _media(status['media']);
    final partSize = lecturerId(status['part_size']);
    // Never allocate an entire large video in memory.
    if (partSize > 64 * 1024 * 1024 || status['uploaded_parts'] is! List) {
      throw AppFailure.invalidData;
    }
    final uploaded = (status['uploaded_parts'] as List).map(lecturerId).toSet();
    final total = (size / partSize).ceil();
    for (var number = 1; number <= total; number++) {
      repository.lease.check();
      final start = (number - 1) * partSize;
      final end = (start + partSize).clamp(0, size);
      if (!uploaded.contains(number)) {
        final result = lecturerObject(
          await repository.write('$path/parts/$number'),
        );
        final uri = Uri.tryParse(lecturerText(result['upload_url']));
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          throw AppFailure.invalidData;
        }
        await _storage.putUri<void>(
          uri,
          data: file.openRead(start, end),
          options: Options(
            headers: {
              Headers.contentLengthHeader: end - start,
              Headers.contentTypeHeader: 'application/octet-stream',
            },
            followRedirects: false,
          ),
          cancelToken: repository.cancel,
          onSendProgress: (sent, _) =>
              progress((start + sent).clamp(0, size) / size),
        );
      }
      progress(end / size);
    }
    // The server verifies manifest and byte counts; local progress isn't proof.
    return _media(await repository.write('$path/complete'));
  }

  Record _media(Object? value) {
    final media = lecturerObject(value);
    final url = Uri.tryParse(lecturerText(media['url']));
    if (media['type'] != 'VIDEO' ||
        lecturerText(media['key']).isEmpty ||
        url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty) {
      throw AppFailure.invalidData;
    }
    return media;
  }

  void dispose() => _storage.close(force: true);
}
