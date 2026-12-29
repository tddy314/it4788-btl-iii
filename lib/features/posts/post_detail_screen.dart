import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_states.dart';
import 'post_card.dart';
import 'post_composer_screen.dart';
import 'post_models.dart';
import 'posts_repository.dart';
import 'report_post_screen.dart';
import 'comments_screen.dart';
import '../lecturer/lecturer_note_editor.dart';

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    super.key,
    required this.id,
    this.initial,
    this.onChanged,
    this.onUnavailable,
    this.initialAction,
    this.onCommentDeleted,
  });
  final int id;
  final Post? initial;
  final ValueChanged<Post>? onChanged;
  final VoidCallback? onUnavailable;
  final String? initialAction;
  final ValueChanged<PostComment>? onCommentDeleted;
  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  PostsRepository? _repo;
  Post? _post;
  AppFailure? _failure;
  bool _busy = false, _deleting = false, _deleteUncertain = false;
  bool _readingCount = false, _countAgain = false;
  int _commentRevision = 0;
  final _cancel = CancelToken();
  late String? _pendingAction = widget.initialAction;

  void _runInitialAction() {
    if (!mounted || _busy || _post == null || _pendingAction == null) return;
    final action = _pendingAction;
    _pendingAction = null;
    final owner =
        _post!.author.id?.toString() ==
        AppScope.of(context).session.tokens?.userId;
    if (owner && action == 'edit' && _post!.type == 'SOCIAL_POST') _edit();
    if (owner && action == 'delete') _delete();
    if (action == 'lecturer-note') {
      if (_post!.canEditLecturerNote &&
          _post!.type == 'QUESTION_APPROVED_NOTIFICATION') {
        _editLecturerNote();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Bạn không có quyền sửa ghi chú trên bài vinh danh này.',
            ),
          ),
        );
      }
    }
    if (!owner && action == 'report') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ReportPostScreen(postId: widget.id),
        ),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repo != null) return;
    _repo = PostsRepository(AppScope.of(context).api);
    _post = widget.initial;
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_busy) return;
    final commentRevision = _commentRevision;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final post = await _repo!.get(widget.id, cancel: _cancel);
      if (!mounted) return;
      setState(() {
        _post = commentRevision != _commentRevision && _post != null
            ? post.withCommentCount(_post!.commentCount)
            : post;
        _deleteUncertain = false;
      });
      widget.onChanged?.call(_post!);
      WidgetsBinding.instance.addPostFrameCallback((_) => _runInitialAction());
    } on AppFailure catch (e) {
      if (!mounted) return;
      setState(() => _failure = e);
      if (accessRevoked(e)) {
        _post = null;
        widget.onUnavailable?.call();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshCommentCount() async {
    ++_commentRevision;
    if (_readingCount) {
      _countAgain = true;
      return;
    }
    _readingCount = true;
    final user = _repo!.api.session.tokens?.userId;
    bool current() => mounted && _repo!.api.session.tokens?.userId == user;
    try {
      do {
        _countAgain = false;
        final revision = _commentRevision;
        try {
          final fresh = await _repo!.get(widget.id, cancel: _cancel);
          if (!current()) return;
          if (revision != _commentRevision) continue;
          final post = _post;
          if (post != null) {
            setState(() => _post = post.withCommentCount(fresh.commentCount));
            widget.onChanged?.call(_post!);
          }
        } on AppFailure catch (error) {
          if (!current()) return;
          if (accessRevoked(error)) {
            setState(() => _post = null);
            widget.onUnavailable?.call();
          }
        }
      } while (_countAgain && current());
    } finally {
      _readingCount = false;
    }
  }

  Future<void> _edit() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => PostComposerScreen(original: _post)),
    );
    if (id != null && mounted) await _load();
  }

  Future<void> _editLecturerNote() async {
    final post = await Navigator.of(context).push<Post>(
      MaterialPageRoute(builder: (_) => LecturerNoteEditor(postId: widget.id)),
    );
    if (!mounted) return;
    if (post != null) {
      setState(() => _post = post);
      widget.onChanged?.call(post);
    }
    await _load();
  }

  Future<void> _delete() async {
    if (_deleting) return;
    if (_deleteUncertain) {
      await _load();
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Xóa bài viết?'),
        content: const Text('Bài viết và ảnh/video đính kèm sẽ bị xóa.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Xóa bài'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await _repo!.delete(widget.id, cancel: _cancel);
      if (!mounted) return;
      widget.onUnavailable?.call();
      Navigator.of(context).pop();
    } on AppFailure catch (e) {
      if (!mounted) return;
      _deleteUncertain = uncertainWrite(e);
      setState(() => _failure = e);
      if (accessRevoked(e)) {
        _post = null;
        widget.onUnavailable?.call();
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _post;
    final owner =
        p?.author.id?.toString() == AppScope.of(context).session.tokens?.userId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bài viết'),
        actions: [
          if (p != null)
            PopupMenuButton<String>(
              enabled: !_deleting && !_busy,
              onSelected: (action) {
                if (action == 'edit') _edit();
                if (action == 'delete') _delete();
                if (action == 'lecturer-note') _editLecturerNote();
                if (action == 'report') {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ReportPostScreen(postId: widget.id),
                    ),
                  );
                }
              },
              itemBuilder: (_) => [
                if (p.type == 'QUESTION_APPROVED_NOTIFICATION' &&
                    p.canEditLecturerNote)
                  PopupMenuItem(
                    value: 'lecturer-note',
                    child: Text(
                      p.lecturerNote.isEmpty
                          ? 'Thêm ghi chú giảng viên'
                          : 'Sửa ghi chú giảng viên',
                    ),
                  ),
                if (owner && p.type == 'SOCIAL_POST')
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Sửa bài viết'),
                  ),
                if (owner)
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      _deleteUncertain
                          ? 'Kiểm tra kết quả xóa'
                          : 'Xóa bài viết',
                    ),
                  ),
                if (!owner)
                  const PopupMenuItem(
                    value: 'report',
                    child: Text('Báo cáo bài viết'),
                  ),
              ],
            ),
        ],
      ),
      body: p == null
          ? _busy && _failure == null
                ? const AppLoadingState()
                : AppErrorState(
                    message: _failure?.message ?? 'Đang tải…',
                    onRetry: _load,
                  )
          : CommentsScreen(
              postId: widget.id,
              postAuthorId: p.author.id,
              embedded: true,
              threadedPages: true,
              onMutation: _refreshCommentCount,
              onCommentDeleted: widget.onCommentDeleted,
              onRefreshHeader: _load,
              headerBuilder: (reply) => Column(
                children: [
                  if (_busy || _deleting) const AppLoadingLine(),
                  if (_failure != null)
                    AppErrorState(
                      message: _deleteUncertain
                          ? 'Chưa rõ bài đã xóa hay chưa. Kiểm tra lại trước khi thực hiện tiếp.'
                          : _failure!.message,
                      onRetry: _load,
                    ),
                  PostCard(
                    post: p,
                    repository: _repo!,
                    expanded: true,
                    onComments: reply,
                    onChanged: (post) {
                      setState(() => _post = post);
                      widget.onChanged?.call(post);
                    },
                    onUnavailable: () {
                      setState(() => _post = null);
                      widget.onUnavailable?.call();
                      unawaited(_load());
                    },
                  ),
                ],
              ),
            ),
    );
  }
}
