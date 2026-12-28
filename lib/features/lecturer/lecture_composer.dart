import 'package:it4788_btl/core/widgets/sqb_select.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../core/validation/validators.dart';
import '../posts/post_models.dart';
import '../posts/post_detail_screen.dart';
import 'lecturer_repository.dart';
import 'lecture_video_service.dart';

class LectureComposer extends StatefulWidget {
  const LectureComposer({super.key, required this.repository});
  final LecturerRepository repository;
  @override
  State<LectureComposer> createState() => _LectureComposerState();
}

class _LectureComposerState extends State<LectureComposer> {
  final _text = TextEditingController();
  late final _upload = LectureVideoService(widget.repository);
  List<Record> _classes = [];
  int? _subject, _confirmedId;
  String? _id, _path, _fileName, _error;
  Record? _media;
  double? _progress;
  bool _ready = false, _busy = false, _uncertain = false;
  Future<void> _writes = Future.value();
  static const _name = 'lecturer/lecture-composer';
  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final draft = await widget.repository.dependencies.drafts.read(
        userId: widget.repository.lease.userId,
        name: _name,
      );
      if (!mounted || !widget.repository.lease.active) return;
      if (draft != null) {
        _text.text = lecturerText(draft['content']);
        _subject = draft['subject'] as int?;
        _id = draft['upload_id'] as String?;
        _path = draft['path'] as String?;
        _fileName = draft['file_name'] as String?;
        _media = draft['media'] == null ? null : lecturerObject(draft['media']);
        _uncertain = draft['uncertain'] == true;
        _confirmedId = draft['confirmed_id'] as int?;
      }
      _classes = lecturerItems(
        await widget.repository.read('lecturer/course-classes/my-classes'),
      );
      if (!_classes.any((c) => c['subject_id'] == _subject)) _subject = null;
    } catch (e) {
      _error = lecturerError(e);
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _save() {
    final data = {
      'content': _text.text,
      'subject': _subject,
      'upload_id': _id,
      'path': _path,
      'file_name': _fileName,
      'media': _media,
      'uncertain': _uncertain,
      'confirmed_id': _confirmedId,
    };
    final next = _writes.then(
      (_) => widget.repository.dependencies.drafts.save(
        userId: widget.repository.lease.userId,
        name: _name,
        data: data,
      ),
    );
    _writes = next.catchError((Object _) {});
    return next;
  }

  void _draft() {
    unawaited(
      _save().catchError((Object _) {
        if (mounted) {
          setState(() => _error = 'Không lưu được bản nháp bài giảng.');
        }
      }),
    );
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final source = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (source == null || !mounted || !widget.repository.lease.active) return;
      final size = await source.length();
      if (size <= 0 || size > 2 * 1024 * 1024 * 1024) {
        throw const AppFailure(
          FailureKind.rejected,
          'Chọn video lớn hơn 0 và tối đa 2 GiB.',
        );
      }
      final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
      bytes[6] = (bytes[6] & 15) | 64;
      bytes[8] = (bytes[8] & 63) | 128;
      final hex = bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
      final id =
          '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
      final root = await getApplicationSupportDirectory();
      final dir = Directory(
        '${root.path}/lectures/${widget.repository.lease.userId}',
      );
      await dir.create(recursive: true);
      final target = '${dir.path}/$id.video';
      await File(source.path).copy(target);
      if (!mounted || !widget.repository.lease.active) return;
      final previous = _path;
      _id = id;
      _path = target;
      _fileName = source.name;
      _media = null;
      await _save();
      if (previous != null) {
        await _removeLocal(previous);
      }
    } catch (e) {
      if (mounted) setState(() => _error = lecturerError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    if (_busy || _uncertain) return;
    final error =
        Validators.requiredText(_text.text) ??
        Validators.maxWords(_text.text, 500);
    if (error != null || _subject == null || _id == null || _path == null) {
      setState(() => _error = error ?? 'Chọn môn học và video bài giảng.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _save();
      _media = await _upload.upload(
        id: _id!,
        file: File(_path!),
        name: _fileName!,
        progress: (v) {
          if (mounted && widget.repository.lease.active) {
            setState(() => _progress = v);
          }
        },
      );
      await _save();
      _uncertain = true;
      await _save();
      final value = await widget.repository.write(
        'posts',
        data: {
          'content': _text.text.trim(),
          'visibility': 'PUBLIC',
          'post_type': 'LEARNING_VIDEO',
          'subject_id': _subject,
          'media_urls': [_media],
        },
      );
      _confirmedId = Post.fromJson(value).id;
      await _save();
      if (!mounted || !widget.repository.lease.active) return;
      await _openConfirmed();
    } catch (e) {
      if (!mounted || !widget.repository.lease.active) return;
      if (e is AppFailure &&
          [400, 403, 404, 409, 412, 422].contains(e.statusCode)) {
        _uncertain = false;
        try {
          await _save();
        } catch (_) {}
      }
      setState(() => _error = lecturerError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openConfirmed() async {
    final id = _confirmedId;
    if (id == null) return;
    await widget.repository.dependencies.drafts.remove(
      userId: widget.repository.lease.userId,
      name: _name,
    );
    if (_path != null) {
      await _removeLocal(_path!);
    }
    if (mounted) {
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => PostDetailScreen(id: id)),
      );
    }
  }

  Future<void> _removeLocal(String path) async {
    try {
      final root = await getApplicationSupportDirectory();
      final allowed = Directory(
        '${root.path}/lectures/${widget.repository.lease.userId}',
      );
      final file = File(path);
      if (!await file.exists() || !await allowed.exists()) return;
      final resolvedRoot = await allowed.resolveSymbolicLinks();
      final resolvedFile = await file.resolveSymbolicLinks();
      if (resolvedFile.startsWith('$resolvedRoot${Platform.pathSeparator}')) {
        await file.delete();
      }
    } catch (_) {
      /* Cleanup cannot turn a confirmed post into a failed post. */
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _upload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subjects = <int, String>{
      for (final c in _classes)
        lecturerId(c['subject_id']): lecturerText(c['subject_name']),
    };
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Đăng video bài giảng')),
        body: SafeArea(
          child: !_ready
              ? const Center(child: Text('Đang tải…'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_error != null) Text(_error!),
                    if (_uncertain && _confirmedId == null)
                      const Text(
                        'Chưa xác nhận bài đã đăng. '
                        'Quay lại bảng tin hoặc bài viết của bạn để kiểm tra; không tự gửi lại.',
                      ),
                    SqbSelect<int>(
                      initialValue: _subject,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Môn học'),
                      items: subjects.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: _busy || _uncertain
                          ? null
                          : (v) {
                              setState(() => _subject = v);
                              _draft();
                            },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _text,
                      enabled: !_busy && !_uncertain,
                      minLines: 4,
                      maxLines: 12,
                      decoration: const InputDecoration(
                        labelText: 'Nội dung bài giảng (tối đa 500 từ)',
                      ),
                      onChanged: (_) => _draft(),
                    ),
                    const SizedBox(height: 16),
                    if (_fileName != null) Text('Video: $_fileName'),
                    OutlinedButton.icon(
                      onPressed: _busy || _uncertain ? null : _pick,
                      icon: const Icon(Icons.video_library_outlined),
                      label: const Text('Chọn video MP4 / WebM'),
                    ),
                    if (_progress != null)
                      LinearProgressIndicator(value: _progress),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : _confirmedId != null
                          ? _openConfirmed
                          : _uncertain
                          ? null
                          : _send,
                      child: Text(
                        _busy
                            ? 'Đang gửi…'
                            : _confirmedId != null
                            ? 'Mở bài đã đăng'
                            : 'Đăng bài giảng',
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
