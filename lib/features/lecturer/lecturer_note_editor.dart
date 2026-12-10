import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_states.dart';
import '../posts/post_models.dart';
import '../relationships/social_scope.dart';
import 'lecturer_repository.dart';

class LecturerNoteRepository {
  LecturerNoteRepository(this.lecturer);
  final LecturerRepository lecturer;
  Future<Post> read(int id) async {
    final post = Post.fromJson(await lecturer.read('posts/$id'));
    if (post.id != id) {
      throw AppFailure.invalidData;
    }
    return post;
  }

  Future<Post> save(int id, String content, {required String baseNote}) async {
    final text = content.trim();
    if (text.isEmpty) {
      throw const AppFailure(FailureKind.rejected, 'Nhập nội dung ghi chú.');
    }
    final current = await read(id);
    if (current.type != 'QUESTION_APPROVED_NOTIFICATION' ||
        !current.canEditLecturerNote) {
      throw const AppFailure(
        FailureKind.forbidden,
        'Bạn không có quyền sửa ghi chú trên bài vinh danh này.',
      );
    }
    // A previous PUT may have succeeded despite a lost response.
    if (current.lecturerNote == text) return current;
    if (current.lecturerNote != baseNote) {
      throw const AppFailure(
        FailureKind.rejected,
        'Ghi chú đã được thay đổi. Tải lại ghi chú hiện tại để kiểm tra trước khi lưu.',
        statusCode: 412,
      );
    }
    await lecturer.write(
      'posts/$id/lecturer-notes',
      method: 'PUT',
      data: {'content': text},
    );
    final confirmed = await read(id);
    if (confirmed.lecturerNote != text) {
      throw const AppFailure(
        FailureKind.rejected,
        'Ghi chú đã thay đổi. Hãy tải lại để kiểm tra.',
      );
    }
    return confirmed;
  }
}

class LecturerNoteEditor extends StatefulWidget {
  const LecturerNoteEditor({super.key, required this.postId});
  final int postId;
  @override
  State<LecturerNoteEditor> createState() => _LecturerNoteEditorState();
}

class _LecturerNoteEditorState extends State<LecturerNoteEditor> {
  final _text = TextEditingController();
  LecturerRepository? _lecturer;
  late LecturerNoteRepository _repository;
  String? _error;
  String _base = '', _serverNote = '';
  bool _ready = false,
      _loading = false,
      _busy = false,
      _writable = false,
      _hasText = false;
  Future<void> _writes = Future.value();
  String get _name => 'lecturer/post-note/${widget.postId}';
  bool get _active => mounted && _lecturer!.lease.active;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lecturer != null) return;
    _lecturer = LecturerRepository(
      AppScope.of(context),
      SocialScope.maybeOf(context)!.lease(),
    );
    _repository = LecturerNoteRepository(_lecturer!);
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final draft = await _lecturer!.dependencies.drafts.read(
        userId: _lecturer!.lease.userId,
        name: _name,
      );
      if (!_active) return;
      if (draft != null && draft['content'] is String) {
        _text.text = draft['content'] as String;
        _base = lecturerText(draft['base_note']);
        _hasText = true;
      }
    } catch (_) {
      if (_active) _error = 'Không đọc được nháp ghi chú trên máy.';
    }
    if (!_active) return;
    setState(() => _ready = true);
    await _load(acceptBase: !_hasText);
  }

  Future<void> _load({bool acceptBase = true}) async {
    if (_loading || _busy) return;
    setState(() {
      _loading = true;
      _error = null;
      _writable = false;
    });
    try {
      final post = await _repository.read(widget.postId);
      if (!_active) return;
      _serverNote = post.lecturerNote;
      _writable =
          post.canEditLecturerNote &&
          post.type == 'QUESTION_APPROVED_NOTIFICATION';
      if (!_hasText) {
        _text.text = post.lecturerNote;
        _hasText = true;
      }
      if (acceptBase) _base = post.lecturerNote;
      if (!_writable) {
        _error = 'Bạn không có quyền sửa ghi chú trên bài vinh danh này.';
      }
      if (_writable &&
          _base != post.lecturerNote &&
          _text.text.trim() != post.lecturerNote) {
        _error = 'Ghi chú đã thay đổi. Nháp vẫn được giữ. Hãy tải lại trước khi lưu.';
      }
    } catch (e) {
      if (_active) _error = lecturerError(e);
    } finally {
      if (_active) setState(() => _loading = false);
    }
  }

  Future<void> _saveDraft() {
    final data = {'content': _text.text, 'base_note': _base};
    final next = _writes.then(
      (_) => _lecturer!.dependencies.drafts.save(
        userId: _lecturer!.lease.userId,
        name: _name,
        data: data,
      ),
    );
    _writes = next.catchError((Object _) {});
    return next;
  }

  Future<void> _save() async {
    if (_busy || _loading || !_writable) return;
    if (_text.text.trim().isEmpty) {
      setState(() => _error = 'Nhập nội dung ghi chú.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _saveDraft();
      final post = await _repository.save(
        widget.postId,
        _text.text,
        baseNote: _base,
      );
      if (!mounted || !_active) return;
      try {
        await _lecturer!.dependencies.drafts.remove(
          userId: _lecturer!.lease.userId,
          name: _name,
        );
      } catch (_) {
        /* A confirmed save remains confirmed when cleanup fails. */
      }
      if (mounted && _active) Navigator.pop(context, post);
    } catch (e) {
      if (!_active) return;
      if (e is AppFailure &&
          [
            FailureKind.forbidden,
            FailureKind.notFound,
            FailureKind.unauthorized,
          ].contains(e.kind)) {
        _writable = false;
      }
      setState(() => _error = lecturerError(e));
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _lecturer?.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Ghi chú giảng viên')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading || !_ready) const AppLoadingLine(),
            const Text(
              'Ghi chú chuyên môn trên bài vinh danh. Chỉ giảng viên phụ trách lớp được phép chỉnh sửa.',
            ),
            if (_serverNote.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: SelectableText('Ghi chú hiện tại: $_serverNote'),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              enabled: _ready && !_busy,
              minLines: 4,
              maxLines: 12,
              decoration: const InputDecoration(labelText: 'Nội dung ghi chú'),
              onChanged: (_) {
                _hasText = true;
                unawaited(
                  _saveDraft().catchError((Object _) {
                    if (_active) {
                      setState(() => _error = 'Không lưu được nháp trên máy.');
                    }
                  }),
                );
              },
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!),
              ),
            TextButton.icon(
              onPressed: _loading || _busy ? null : _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Tải ghi chú hiện tại'),
            ),
            FilledButton(
              onPressed: !_ready || _busy || _loading || !_writable
                  ? null
                  : _save,
              child: Text(_busy ? 'Đang lưu…' : 'Lưu ghi chú'),
            ),
          ],
        ),
      ),
    ),
  );
}
