import 'dart:io';

import 'package:flutter/services.dart';

import 'package:video_player/video_player.dart';

import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../core/media/media_upload_service.dart';
import '../../core/network/api_client.dart';
import 'post_models.dart';
import 'android_video_export.dart';

class DraftAttachment {
  DraftAttachment({
    required this.path,
    required this.type,
    required this.mime,
    required this.size,
    required this.width,
    required this.height,
    this.duration,
    this.uploaded,
    this.uncertain = false,
  });
  final String path, type, mime;
  final int size, width, height;
  final int? duration;
  PostMedia? uploaded;
  bool uncertain;
  Map<String, dynamic> toJson() => {
    'path': path,
    'type': type,
    'mime': mime,
    'size': size,
    'width': width,
    'height': height,
    'duration': duration,
    'uploaded': uploaded?.toJson(),
    'uncertain': uncertain,
  };
  factory DraftAttachment.fromJson(Object? value) {
    final j = object(value);
    return DraftAttachment(
      path: j['path'] as String,
      type: j['type'] as String,
      mime: j['mime'] as String,
      size: j['size'] as int,
      width: j['width'] as int,
      height: j['height'] as int,
      duration: j['duration'] as int?,
      uploaded: j['uploaded'] == null
          ? null
          : PostMedia.fromJson(j['uploaded']),
      uncertain: j['uncertain'] == true,
    );
  }
}

class PostMediaService {
  PostMediaService(this.api);
  final ApiClient api;
  final _android = AndroidVideoExport();
  Future<void> cancelConversion() => _android.cancel();
  Future<DraftAttachment> prepareVideo(
    XFile source,
    String userId,
    void Function(double?) progress,
  ) {
    if (!Platform.isAndroid) return inspect(source, userId);
    return _android.run(
      source.path,
      (path) => _inspectFile(XFile(path), userId, true),
      progress,
    );
  }

  static const imageBytes = 4 * 1024 * 1024, videoBytes = 10 * 1024 * 1024;
  static void validateSizeDuration(
    int size, {
    required bool video,
    Duration? duration,
  }) {
    if (size <= 0 || size > (video ? videoBytes : imageBytes)) {
      throw AppFailure(
        FailureKind.rejected,
        video
            ? 'Video phải có dung lượng từ 1 byte đến 10 MB.'
            : 'Ảnh phải có dung lượng từ 1 byte đến 4 MB.',
      );
    }
    if (video &&
        (duration == null ||
            duration < const Duration(seconds: 1) ||
            duration > const Duration(seconds: 10))) {
      throw const AppFailure(
        FailureKind.rejected,
        'Video phải dài từ 1 đến 10 giây.',
      );
    }
  }

  Future<DraftAttachment> inspect(
    XFile source,
    String userId, {
    bool copy = true,
  }) async {
    final size = await source.length();
    final lower = source.path.toLowerCase();
    if (copy &&
        Platform.isIOS &&
        (lower.endsWith('.mov') ||
            lower.endsWith('.m4v') ||
            (lower.endsWith('.mp4') && size > videoBytes))) {
      try {
        final converted = await const MethodChannel('sqb.post_video')
            .invokeMethod<String>('exportMP4', source.path);
        if (converted == null || converted == source.path) {
          throw AppFailure.invalidData;
        }
        try {
          return await _inspectFile(XFile(converted), userId, true);
        } finally {
          try {
            await File(converted).delete();
          } on FileSystemException {
            /* iOS also purges temporary files. */
          }
        }
      } on PlatformException catch (e) {
        throw AppFailure(
          FailureKind.rejected,
          e.code == 'duration'
              ? 'Video phải dài từ 1 đến 10 giây.'
              : 'Không chuyển được video này sang MP4. Hãy chọn video khác.',
        );
      }
    }
    return _inspectFile(source, userId, copy);
  }

  Future<DraftAttachment> _inspectFile(
    XFile source,
    String userId,
    bool copy,
  ) async {
    final size = await source.length();
    if (size <= 0 || size > videoBytes) {
      throw const AppFailure(
        FailureKind.rejected,
        'Tệp rỗng hoặc vượt 10 MB. Hãy chọn video ngắn hơn hoặc giảm dung lượng.',
      );
    }
    final bytes = await source.readAsBytes();
    bool starts(List<int> signature) =>
        bytes.length >= signature.length &&
        List.generate(
          signature.length,
          (i) => bytes[i] == signature[i],
        ).every((v) => v);
    final jpeg = starts([0xff, 0xd8, 0xff]);
    final png = starts([137, 80, 78, 71, 13, 10, 26, 10]);
    final webp =
        bytes.length > 12 &&
        String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
    final video =
        bytes.length > 12 &&
        String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp';
    int width, height;
    int? duration;
    final brand = video ? String.fromCharCodes(bytes.sublist(8, 12)) : '';
    final disguised = RegExp(
      r'\.(jpe?g|png|webp|gif)$',
      caseSensitive: false,
    ).hasMatch(source.path);
    if (video &&
        !disguised &&
        const {
          'isom',
          'iso2',
          'iso4',
          'iso5',
          'iso6',
          'mp41',
          'mp42',
          'avc1',
          'M4V ',
          'MSNV',
          'dash',
        }.contains(brand)) {
      final player = VideoPlayerController.file(File(source.path));
      try {
        await player.initialize().timeout(const Duration(seconds: 12));
        final value = player.value;
        validateSizeDuration(size, video: true, duration: value.duration);
        width = value.size.width.round();
        height = value.size.height.round();
        if (width <= 0 || height <= 0) throw AppFailure.invalidData;
        duration = (value.duration.inMilliseconds / 1000).ceil();
      } on AppFailure {
        rethrow;
      } catch (_) {
        throw const AppFailure(
          FailureKind.rejected,
          'Không đọc được video MP4.',
        );
      } finally {
        await player.dispose();
      }
    } else {
      if (!jpeg && !png && !webp) {
        throw const AppFailure(
          FailureKind.rejected,
          'Chọn ảnh tĩnh JPEG/PNG/WebP hoặc video MP4.',
        );
      }
      validateSizeDuration(size, video: false);
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          width = descriptor.width;
          height = descriptor.height;
          // A thumbnail is sufficient to verify decodability; retain the real
          // pixel dimensions in the upload metadata.
          final codec = await descriptor.instantiateCodec(
            targetWidth: width >= height ? width.clamp(1, 512) : null,
            targetHeight: height > width ? height.clamp(1, 512) : null,
          );
          try {
            if (codec.frameCount != 1) {
              throw const AppFailure(
                FailureKind.rejected,
                'Không hỗ trợ ảnh động.',
              );
            }
            final frame = await codec.getNextFrame();
            frame.image.dispose();
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    }
    final ext = video
        ? 'mp4'
        : jpeg
        ? 'jpg'
        : png
        ? 'png'
        : 'webp';
    var path = source.path;
    if (copy) {
      final root = await getApplicationSupportDirectory();
      final folder = Directory(
        '${root.path}/post_drafts/${Uri.encodeComponent(userId)}',
      );
      await folder.create(recursive: true);
      path = '${folder.path}/${DateTime.now().microsecondsSinceEpoch}.$ext';
      await File(source.path).copy(path);
    }
    return DraftAttachment(
      path: path,
      duration: duration,
      type: video ? 'VIDEO' : 'IMAGE',
      mime: video
          ? 'video/mp4'
          : jpeg
          ? 'image/jpeg'
          : 'image/$ext',
      size: size,
      width: width,
      height: height,
    );
  }

  Future<PostMedia> upload(
    DraftAttachment file,
    CancelToken cancel,
    void Function(int, int) progress,
  ) async {
    // Core's upload wrapper does not expose multipart MIME metadata. This
    // feature adapter keeps the shared authenticated client and adds that field.
    return api.request(
      'medias/upload',
      method: 'POST',
      query: {'purpose': 'POST'},
      cancelToken: cancel,
      onSendProgress: progress,
      data: FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          contentType: DioMediaType.parse(file.mime),
        ),
      }),
      decode: (v) {
        final j = object(v);
        final uploaded = UploadedMedia.fromJson(v);
        if (uploaded.mediaType != file.type ||
            uploaded.objectKey.isEmpty ||
            uploaded.fileSize <= 0) {
          throw AppFailure.invalidData;
        }
        return PostMedia.fromJson({
          'url': j['url'],
          'key': j['object_key'],
          'type': j['media_type'],
          'size': j['file_size'],
          'width': j['width'] ?? file.width,
          'height': j['height'] ?? file.height,
          'duration': file.duration,
        });
      },
    );
  }

  Future<void> removeLocal(DraftAttachment file, String userId) async {
    final root = await getApplicationSupportDirectory();
    final folder = Directory(
      '${root.path}/post_drafts/${Uri.encodeComponent(userId)}',
    ).absolute.path;
    final target = File(file.path).absolute;
    if (target.parent.path == folder && await target.exists()) {
      await target.delete();
    }
  }
}
