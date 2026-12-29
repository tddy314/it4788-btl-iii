import 'package:it4788_btl/core/widgets/sqb_refresh.dart';
import 'package:it4788_btl/core/widgets/sqb_select.dart';

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/text/emote_converter.dart';

import '../../app/app_scope.dart';
import '../../core/errors/app_failure.dart';
import '../../core/network/connection_monitor.dart';
import '../../core/storage/draft_store.dart';
import '../../core/validation/validators.dart';
import '../../core/widgets/app_states.dart';
import 'comment_row.dart';
import 'paged_controller.dart';
import 'post_models.dart';
import 'posts_repository.dart';
import 'comment_preview.dart';

/// Reuses draft/write handling for direct-thread pages and the legacy sheet.
/// Comment reactions are unavailable in the published API target enum.
class CommentsScreen extends StatefulWidget {
  const CommentsScreen({
    super.key,
    required this.postId,
    this.postAuthorId,
    this.parentId,
    this.embedded = false,
    this.scrollController,
    this.onClose,
    this.onMutation,
    this.threadedPages = false,
    this.parentComment,
    this.headerBuilder,
    this.ancestors = const {},
    this.onRefreshHeader,
    this.onCommentDeleted,
  });
  final int postId;
  final int? postAuthorId;
  final int? parentId;
  final bool embedded;
  final ScrollController? scrollController;
  final VoidCallback? onClose;
  final VoidCallback? onMutation;
  final bool threadedPages;
  final PostComment? parentComment;
  final Widget Function(VoidCallback reply)? headerBuilder;
  final Set<int> ancestors;
  final Future<void> Function()? onRefreshHeader;
  final ValueChanged<PostComment>? onCommentDeleted;
  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  PagedController<PostComment>? _list;
  late PostsRepository _repo;
  late DraftStore _drafts;
  late String _user;
  PostComment? _replyTarget;
  String _sort = 'newest';
  bool _childOpen = false;
  int _previewRevision = 0;
  int? _parentTotal;
  final _inputFocus = FocusNode();
  final _replies = <int, PagedController<PostComment>>{};
  final _confirmedReplies = <int, Map<int, PostComment>>{};
  // (adjusted total, server snapshot it was based on). A newer parent total
  // must supersede a local adjustment after refresh/load-more.
  final _replyCounts = <int, (int, int)>{};

  Iterable<PostComment> get _knownComments sync* {
    yield* _list?.items ?? <PostComment>[];
    yield* _confirmedComments.values;
    for (final list in _replies.values) {
      yield* list.items;
    }
    for (final items in _confirmedReplies.values) {
      yield* items.values;
    }
  }

  int _replyCount(PostComment parent) {
    final list = _replies[parent.id];
    // A complete fetched thread is more precise than a stale parent snapshot.
    // Never treat the first page (or the controller's memory cap) as the total.
    if (list != null &&
        list.savedAt != null &&
        !list.hasNext &&
        list.items.length < 200) {
      return <int>{
        for (final c in list.items)
          if (!c.deleted) c.id,
        for (final c in _confirmedReplies[parent.id]?.values ?? <PostComment>[])
          if (!c.deleted) c.id,
      }.length;
    }
    final adjusted = _replyCounts[parent.id];
    return adjusted != null && adjusted.$2 == parent.replyCount
        ? adjusted.$1
        : parent.replyCount;
  }

  void _adjustReplyCount(int parentId, int delta) {
    for (final parent in _knownComments) {
      if (parent.id == parentId) {
        final total = (_replyCount(parent) + delta).clamp(0, 1 << 31);
        _replyCounts[parentId] = (total, parent.replyCount);
        return;
      }
    }
  }

  String get _name =>
      'comment/${widget.postId}/${_replyTarget?.id ?? widget.parentId ?? 'root'}';
  final _text = TextEditingController();
  final _cancel = CancelToken();
  bool _sending = false, _uncertain = false, _ready = false, _reviewed = false;
  bool _durable = true;
  String? _pendingContent;
  final _confirmedComments = <int, PostComment>{};
  final _deleting = <int>{};
  final _deleteUnknown = <int>{};
  final _deletePrompts = <int>{};
  bool _parentRemoved = false;
  String? _message;
  Future<void> _writes = Future.value();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list != null) return;
    final d = AppScope.of(context);
    _repo = PostsRepository(d.api);
    _drafts = d.drafts;
    _user = d.session.tokens!.userId;
    _list = PagedController(
      session: d.session,
      id: (PostComment c) => c.id,
      fetch: (after, cancel) => _repo.comments(
        widget.postId,
        parent: widget.parentId,
        after: after,
        sort: _sort,
        cancel: cancel,
      ),
    );
    _list!.addListener(_changed);
    unawaited(_list!.start());
    unawaited(_restore());
  }

  void _changed() {
    if (_list != null) {
      _discardStaleReplyCounts(_list!.items);
      final received = _list!.items.map((c) => c.id).toSet();
      _confirmedComments.removeWhere((id, _) => received.contains(id));
      if (_list!.failure != null && accessRevoked(_list!.failure!)) {
        _confirmedComments.clear();
      }
    }
    if (mounted) setState(() {});
  }

  void _discardStaleReplyCounts(Iterable<PostComment> comments) {
    for (final parent in comments) {
      final adjusted = _replyCounts[parent.id];
      if (adjusted != null && adjusted.$2 != parent.replyCount) {
        _replyCounts.remove(parent.id);
      }
    }
  }

  Future<void> _restore() async {
    try {
      final name = _name;
      final draft = await _drafts.read(userId: _user, name: name);
      if (!mounted || !_list!.active || name != _name) return;
      _text.text = textValue(draft?['content']);
      _uncertain = draft?['uncertain'] == true;
      _pendingContent = _uncertain
          ? (draft?['pending_content'] as String?)
          : null;
      if (_uncertain && _pendingContent == null) {
        _pendingContent = EmoteConverter.convert(_text.text.trim());
      }
    } catch (_) {
      _message = 'Không đọc được bản nháp bình luận.';
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _save() {
    final name = _name;
    final data = {
      'content': _text.text,
      'uncertain': _uncertain,
      'pending_content': _pendingContent,
    };
    _writes = _writes
        .then((_) async {
          await _drafts.save(userId: _user, name: name, data: data);
          _durable = true;
        })
        .catchError((Object _) {
          _durable = false;
          if (mounted) {
            setState(
              () => _message = 'Không lưu được bản nháp bình luận trên máy.',
            );
          }
        });
    return _writes;
  }

  Future<void> _send() async {
    if (!_ready || _sending || _uncertain || !_list!.active) return;
    final invalid =
        Validators.requiredText(_text.text) ??
        Validators.maxWords(_text.text, 500);
    if (invalid != null) {
      setState(() => _message = invalid);
      return;
    }
    if (_repo.api.connection.status == ConnectionStatus.offline) {
      setState(() => _message = AppFailure.offline.message);
      return;
    }
    final content = _text.text;
    final parentId = _replyTarget?.id ?? widget.parentId;
    var writeStarted = false;
    setState(() {
      _sending = true;
      _pendingContent = EmoteConverter.convert(content.trim());
      _message = null;
      _reviewed = false;
    });
    try {
      await _repo.api.connection.check();
      if (_repo.api.connection.status == ConnectionStatus.offline) {
        if (mounted && _list!.active) {
          setState(() => _message = AppFailure.offline.message);
        }
        return;
      }
      if (!mounted || !_list!.active) return;
      final recipients = <int?>{
        widget.postAuthorId,
        (_replyTarget ?? widget.parentComment)?.author.id,
      }.whereType<int>().where((id) => id.toString() != _user);
      for (final id in recipients) {
        final blocked = await _repo.api.get(
          'users/$id/relationship-stats',
          cancelToken: _cancel,
          decode: (data) {
            if (data is! Map || data['user_id']?.toString() != id.toString()) {
              throw AppFailure.invalidData;
            }
            final relation = data['relationship_with_me'];
            if (relation is! Map || relation['blocked'] is! bool) {
              throw AppFailure.invalidData;
            }
            return relation['blocked'] == true;
          },
        );
        if (!mounted || !_list!.active) return;
        if (blocked) {
          _pendingContent = null;
          _message = 'Không thể bình luận lúc này. Đã giữ nội dung trong ô nhập. Khi có thể, hãy nhấn Gửi lại.';
          await _save();
          return;
        }
      }
      _uncertain = true;
      await _save();
      if (!mounted || !_list!.active) return;
      if (!_durable) {
        _uncertain = false;
        throw const AppFailure(
          FailureKind.storage,
          'Không lưu được trạng thái gửi. Chưa gửi bình luận.',
        );
      }
      writeStarted = true;
      final confirmed = await _repo.comment(
        widget.postId,
        content,
        parent: parentId,
        cancel: _cancel,
      );
      if (!mounted || !_list!.active) return;
      _text.clear();
      _uncertain = false;
      setState(() {
        _pendingContent = null;
        if (_replyTarget != null) _adjustReplyCount(parentId!, 1);
        if (_replyTarget == null && widget.parentComment != null) {
          _parentTotal = (_parentTotal ?? widget.parentComment!.replyCount) + 1;
        }
        final confirmedItems = _replyTarget == null
            ? _confirmedComments
            : _confirmedReplies.putIfAbsent(parentId!, () => {});
        confirmedItems[confirmed.id] = confirmed;
        while (confirmedItems.length > 200) {
          confirmedItems.remove(confirmedItems.keys.first);
        }
      });
      widget.onMutation?.call();
      await _save();
      _message = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã gửi bình luận.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      if (_replyTarget != null) await _replies[parentId]?.refresh();
      await _list!.refresh();
    } on AppFailure catch (e) {
      if (!mounted || !_list!.active) return;
      _uncertain = writeStarted && uncertainWrite(e);
      if (!writeStarted ||
          accessRevoked(e) ||
          e.code == '1009' ||
          e.code == '2006') {
        _pendingContent = null;
      }
      await _save();
      _message = _uncertain
          ? 'Chưa rõ bình luận đã gửi hay chưa. Tải lại và kiểm tra trước khi gửi lại.'
          : e.message;
      if (accessRevoked(e)) await _list!.invalidate(e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _review() async {
    final list = _replyTarget == null ? _list! : _replies[_replyTarget!.id]!;
    if (list.busy) return;
    await list.refresh();
    if (mounted && _list!.active) {
      setState(() => _reviewed = list.failure == null);
    }
  }

  Future<void> _refresh() async {
    if (_list!.busy) return;
    await widget.onRefreshHeader?.call();
    if (!mounted || !_list!.active) return;
    await _list!.refresh();
    if (!mounted || !_list!.active || _list!.failure != null) return;
    setState(() => _confirmedComments.clear());
    for (final list in _replies.values.toList()) {
      if (!mounted || !_list!.active) return;
      await list.refresh();
    }
  }

  Future<void> _selectReply(PostComment? target) async {
    if (!_ready || _sending || !_list!.active) return;
    if (_uncertain) {
      setState(
        () => _message =
            'Hãy kiểm tra kết quả gửi trước khi đổi bình luận đang trả lời.',
      );
      return;
    }
    if (_replyTarget?.id == target?.id) {
      _inputFocus.requestFocus();
      return;
    }
    setState(() => _ready = false);
    await _save();
    if (!mounted || !_list!.active) return;
    if (!_durable) {
      setState(() => _ready = true);
      return;
    }
    setState(() {
      _replyTarget = target;
      _text.clear();
      _pendingContent = null;
      _message = null;
      _reviewed = false;
    });
    if (target != null && !_replies.containsKey(target.id)) {
      final id = target.id;
      final list = PagedController<PostComment>(
        session: _repo.api.session,
        id: (comment) => comment.id,
        fetch: (after, cancel) => _repo.comments(
          widget.postId,
          parent: id,
          after: after,
          cancel: cancel,
        ),
      );
      _replies[id] = list;
      list.addListener(() {
        if (!mounted) return;
        _discardStaleReplyCounts(list.items);
        final received = list.items.map((c) => c.id).toSet();
        _confirmedReplies[id]?.removeWhere((id, _) => received.contains(id));
        if (list.failure != null && accessRevoked(list.failure!)) {
          _confirmedReplies.remove(id);
        }
        setState(() {});
      });
      unawaited(list.start());
    }
    await _restore();
    if (mounted && _list!.active) _inputFocus.requestFocus();
  }

  Future<void> _allowRetry() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Đã kiểm tra bình luận?'),
        content: const Text(
          'Kiểm tra bình luận đã gửi trước khi thử lại để tránh trùng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Chưa có, cho gửi lại'),
          ),
        ],
      ),
    );
    if (yes == true && mounted && _list!.active) {
      setState(() {
        _uncertain = false;
        _pendingContent = null;
      });
      await _save();
    }
  }

  Future<void> _delete(
    PostComment comment, {
    PagedController<PostComment>? thread,
    bool header = false,
  }) async {
    final list = thread ?? _list!;
    if (!list.active ||
        comment.deleted ||
        comment.author.id?.toString() != _user ||
        _sending ||
        _deleting.contains(comment.id) ||
        _deletePrompts.contains(comment.id)) {
      return;
    }
    if (_deleteUnknown.contains(comment.id)) {
      if (list.busy) return;
      setState(() => _deleting.add(comment.id));
      try {
        if (header) {
          if (!await _headerStillExists(comment)) {
            if (mounted && list.active) _finishHeaderDeletion(comment);
            return;
          }
        } else {
          await list.refresh();
          if (!mounted || list.failure != null || !list.active) return;
        }
        if (mounted && list.active) _deleteUnknown.remove(comment.id);
      } on AppFailure catch (error) {
        if (mounted && list.active) _message = error.message;
      } finally {
        if (mounted) setState(() => _deleting.remove(comment.id));
      }
      return;
    }
    if (_repo.api.connection.status == ConnectionStatus.offline) {
      setState(() => _message = AppFailure.offline.message);
      return;
    }
    _deletePrompts.add(comment.id);
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Xóa bình luận của bạn?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    _deletePrompts.remove(comment.id);
    if (yes != true ||
        !mounted ||
        !list.active ||
        _deleting.contains(comment.id)) {
      return;
    }
    setState(() => _deleting.add(comment.id));
    try {
      await _repo.deleteComment(comment.id, cancel: _cancel);
      if (mounted && _list!.active) {
        if (header) {
          _finishHeaderDeletion(comment);
          return;
        }
        if (thread != null) {
          for (final entry in _replies.entries) {
            if (identical(entry.value, thread)) {
              _adjustReplyCount(entry.key, -1);
              break;
            }
          }
        }
        _confirmedComments.remove(comment.id);
        if (thread == null && widget.parentComment != null) {
          _parentTotal =
              ((_parentTotal ?? widget.parentComment!.replyCount) - 1).clamp(
                0,
                1 << 31,
              );
        }
        for (final items in _confirmedReplies.values) {
          items.remove(comment.id);
        }
        list.removeWhere((c) => c.id == comment.id);
        widget.onCommentDeleted?.call(comment);
        widget.onMutation?.call();
      }
    } on AppFailure catch (e) {
      if (!mounted || !list.active) return;
      if (uncertainWrite(e)) _deleteUnknown.add(comment.id);
      _message = e.message;
      if (accessRevoked(e)) await list.refresh();
    } finally {
      if (mounted) setState(() => _deleting.remove(comment.id));
    }
  }

  Future<bool> _headerStillExists(PostComment comment) async {
    int? after;
    final seen = <int>{};
    // Reconcile a lost DELETE response against the parent's direct list;
    // the current page contains its children, not the header itself.
    for (var page = 0; page < 10; page++) {
      final result = await _repo.comments(
        widget.postId,
        parent: comment.parentId,
        after: after,
        sort: 'newest',
        cancel: _cancel,
      );
      for (final item in result.items) {
        if (item.id == comment.id) return !item.deleted;
      }
      if (!result.hasNext) return false;
      if (result.after == null || !seen.add(result.after!)) {
        throw AppFailure.invalidData;
      }
      after = result.after;
    }
    throw const AppFailure(
      FailureKind.rejected,
      'Không thể tải bình luận. Vui lòng thử lại.',
    );
  }

  void _finishHeaderDeletion(PostComment comment) {
    _parentRemoved = true;
    widget.onCommentDeleted?.call(comment);
    widget.onMutation?.call();
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  void _childDeleted(PostComment comment) {
    if (!mounted || !_list!.active) return;
    _confirmedComments.remove(comment.id);
    _list!.removeWhere((c) => c.id == comment.id);
    for (final items in _confirmedReplies.values) {
      items.remove(comment.id);
    }
    if (comment.parentId != null) {
      _adjustReplyCount(comment.parentId!, -1);
      _replies[comment.parentId!]?.removeWhere((c) => c.id == comment.id);
    }
    if (widget.parentId != null && comment.parentId == widget.parentId) {
      _parentTotal =
          ((_parentTotal ?? widget.parentComment?.replyCount ?? 0) - 1).clamp(
            0,
            1 << 31,
          );
    }
    setState(() => _previewRevision++);
    widget.onCommentDeleted?.call(comment);
  }

  @override
  void dispose() {
    _cancel.cancel();
    _list?.removeListener(_changed);
    _list?.dispose();
    _text.dispose();
    _inputFocus.dispose();
    for (final list in _replies.values) {
      list.dispose();
    }
    super.dispose();
  }

  Widget _pendingTile() => CommentRow(
    key: const ValueKey('pending-comment'),
    author: const PostAuthor(null, 'Bạn', ''),
    content: _pendingContent!,
    status: _sending
        ? 'Đang gửi…'
        : _uncertain
        ? 'Chưa xác nhận được'
        : 'Gửi thất bại',
  );

  Future<void> _openComment(PostComment comment) async {
    if (_childOpen ||
        _sending ||
        comment.deleted ||
        !_list!.active ||
        comment.id == widget.parentId ||
        widget.ancestors.contains(comment.id)) {
      return;
    }
    _childOpen = true;
    await _save();
    if (!mounted || !_list!.active) {
      _childOpen = false;
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CommentsScreen(
          postId: widget.postId,
          postAuthorId: widget.postAuthorId,
          parentId: comment.id,
          parentComment: comment,
          ancestors: {
            ...widget.ancestors,
            if (widget.parentId != null) widget.parentId!,
          },
          threadedPages: true,
          onMutation: widget.onMutation,
          onCommentDeleted: _childDeleted,
        ),
      ),
    );
    _childOpen = false;
    if (mounted && _list!.active) {
      setState(() => _previewRevision++);
      await _refresh();
    }
  }

  Future<void> _changeSort(String? value) async {
    if (value == null || value == _sort || _list!.busy || _sending) return;
    // Refresh replaces the cursor; the controller serializes all GETs.
    final previous = _sort;
    setState(() => _sort = value);
    await _refresh();
    if (mounted && _list!.failure != null) setState(() => _sort = previous);
  }

  Widget _commentSection(
    PostComment comment, {
    PagedController<PostComment>? thread,
    Set<int> ancestors = const {},
  }) => comment.deleted
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CommentRow(
              author: comment.author,
              content: comment.content.trim().isEmpty
                  ? 'Không có nội dung văn bản'
                  : comment.content,
              createdAt: comment.createdAt,
              deleted: comment.deleted,
              isReply: ancestors.isNotEmpty,
              showThreadLine: _replies.containsKey(comment.id),
              replyCount: _replyCount(comment),
              replyKey: ValueKey('reply-${comment.id}'),
              onOpen: widget.threadedPages ? () => _openComment(comment) : null,
              onReply: !_ready || _sending
                  ? null
                  : () => widget.threadedPages
                        ? _openComment(comment)
                        : _selectReply(comment),
              canDelete:
                  !comment.deleted && comment.author.id?.toString() == _user,
              deleting: _deleting.contains(comment.id),
              deleteUnknown: _deleteUnknown.contains(comment.id),
              onDelete: () => _delete(comment, thread: thread),
            ),
            if (widget.threadedPages &&
                !comment.deleted &&
                comment.replyCount > 0)
              CommentPreview(
                key: ValueKey(
                  'preview-${comment.id}-${comment.replyCount}-$_previewRevision',
                ),
                postId: widget.postId,
                parentId: comment.id,
                onOpen: _openComment,
              ),
            if (!comment.deleted &&
                !widget.threadedPages &&
                !ancestors.contains(comment.id) &&
                _replies.containsKey(comment.id))
              Container(
                margin: EdgeInsets.only(left: ancestors.length < 2 ? 23 : 0),
                padding: EdgeInsets.only(left: ancestors.length < 2 ? 12 : 0),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: _replyThread(comment, {...ancestors, comment.id}),
              ),
            if (ancestors.isEmpty) const Divider(height: 1),
          ],
        );

  Widget _replyThread(PostComment parent, Set<int> ancestors) {
    final list = _replies[parent.id]!;
    final allowed =
        _list!.active &&
        !(list.failure != null && accessRevoked(list.failure!));
    final replies = <PostComment>[
      if (allowed)
        for (final c
            in (_confirmedReplies[parent.id]?.values.toList() ??
                    <PostComment>[])
                .reversed)
          if (!list.items.any((item) => item.id == c.id)) c,
      ...list.items,
    ].where((c) => !c.deleted).toList();
    return Column(
      key: ValueKey('replies-${parent.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (list.busy) const AppLoadingLine(),
        if (list.failure != null)
          AppErrorState(message: list.failure!.message, onRetry: list.refresh),
        if (allowed && _pendingContent != null && _replyTarget?.id == parent.id)
          _pendingTile(),
        for (final reply in replies)
          _commentSection(reply, thread: list, ancestors: ancestors),
        if (list.hasNext)
          TextButton(
            onPressed: list.busy ? null : list.more,
            child: const Text('Tải thêm phản hồi'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final reviewList = _replyTarget == null ? list : _replies[_replyTarget!.id];
    final canShowContent =
        list?.active == true &&
        !(list!.failure != null && accessRevoked(list.failure!));
    final comments = <PostComment>[
      if (canShowContent)
        for (final confirmed in _confirmedComments.values.toList().reversed)
          if (!list.items.any((c) => c.id == confirmed.id)) confirmed,
      ...?list?.items,
    ].where((c) => !c.deleted).toList();
    final body = SafeArea(
      top: false,
      child: list == null
          ? const AppLoadingState()
          : LayoutBuilder(
              builder: (context, bounds) => Column(
                children: [
                  Expanded(
                    child: SqbRefresh(
                      onRefresh: _refresh,
                      child: ListView(
                        controller: widget.scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        children: [
                          if (widget.headerBuilder != null)
                            widget.headerBuilder!(_inputFocus.requestFocus),
                          if (canShowContent &&
                              widget.parentComment != null &&
                              !widget.parentComment!.deleted &&
                              !_parentRemoved) ...[
                            CommentRow(
                              author: widget.parentComment!.author,
                              content:
                                  widget.parentComment!.content.trim().isEmpty
                                  ? 'Không có nội dung văn bản'
                                  : widget.parentComment!.content,
                              createdAt: widget.parentComment!.createdAt,
                              deleted: widget.parentComment!.deleted,
                              replyCount:
                                  list.savedAt != null &&
                                      !list.hasNext &&
                                      list.items.length < 200
                                  ? comments.where((c) => !c.deleted).length
                                  : _parentTotal ??
                                        widget.parentComment!.replyCount,
                              onReply: _inputFocus.requestFocus,
                              canDelete:
                                  widget.parentComment!.author.id?.toString() ==
                                  _user,
                              deleting: _deleting.contains(
                                widget.parentComment!.id,
                              ),
                              deleteUnknown: _deleteUnknown.contains(
                                widget.parentComment!.id,
                              ),
                              onDelete: () =>
                                  _delete(widget.parentComment!, header: true),
                            ),
                            const Divider(),
                          ],
                          if (widget.threadedPages)
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Phản hồi',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                SqbSelect<String>(
                                  value: _sort,
                                  compact: true,
                                  onChanged: list.busy || _sending
                                      ? null
                                      : _changeSort,
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'newest',
                                      child: Text('Mới nhất'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'oldest',
                                      child: Text('Cũ nhất'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          if (list.failure != null)
                            AppErrorState(
                              message: list.failure!.message,
                              onRetry: _refresh,
                            ),
                          if (list.busy) const AppLoadingLine(),
                          if (_pendingContent != null &&
                              canShowContent &&
                              _replyTarget == null)
                            _pendingTile(),
                          if (list.initialized &&
                              comments.isEmpty &&
                              _pendingContent == null &&
                              !list.busy &&
                              list.failure == null)
                            const AppEmptyState(
                              title: 'Chưa có bình luận',
                              message: 'Hãy bắt đầu cuộc thảo luận.',
                            ),
                          for (final comment in comments)
                            _commentSection(comment),
                          if (list.hasNext)
                            TextButton(
                              onPressed: list.busy ? null : list.more,
                              child: const Text('Tải thêm bình luận'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: bounds.maxHeight * .72,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        border: Border(
                          top: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                      child: SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_message != null &&
                                  _message != list.failure?.message)
                                Text(_message!),
                              if (_uncertain)
                                Wrap(
                                  children: [
                                    TextButton(
                                      onPressed: _sending ? null : _review,
                                      child: const Text('Tải lại để kiểm tra'),
                                    ),
                                    if (_reviewed)
                                      if (reviewList!.items.any(
                                        (entry) =>
                                            !entry.deleted &&
                                            entry.author.id?.toString() ==
                                                _user &&
                                            entry.content ==
                                                EmoteConverter.convert(
                                                  _text.text.trim(),
                                                ),
                                      ))
                                        TextButton(
                                          onPressed: () async {
                                            _text.clear();
                                            setState(() {
                                              _uncertain = false;
                                              _pendingContent = null;
                                              _reviewed = false;
                                              _message = null;
                                            });
                                            await _save();
                                          },
                                          child: const Text(
                                            'Đã thấy bình luận, đóng bản nháp',
                                          ),
                                        ),
                                    if (_reviewed)
                                      TextButton(
                                        onPressed: _allowRetry,
                                        child: const Text(
                                          'Tôi đã kiểm tra, cho gửi lại',
                                        ),
                                      ),
                                  ],
                                ),
                              if (_replyTarget != null && canShowContent)
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Đang trả lời ${_replyTarget!.author.name}',
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Hủy trả lời',
                                      onPressed: !_ready || _sending
                                          ? null
                                          : () => _selectReply(null),
                                      icon: const Icon(Icons.close),
                                    ),
                                  ],
                                ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _text,
                                      focusNode: _inputFocus,
                                      enabled:
                                          _ready && !_sending && !_uncertain,
                                      minLines: 1,
                                      maxLines: 4,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(fontSize: 15, height: 1.4),
                                      onChanged: (_) {
                                        if (_durable) _message = null;
                                        _pendingContent = null;
                                        unawaited(_save());
                                        setState(() {});
                                      },
                                      decoration: InputDecoration(
                                        hintText: _replyTarget == null
                                            ? 'Viết bình luận…'
                                            : 'Viết phản hồi…',
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 12,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .outlineVariant,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          borderSide: BorderSide(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton.filled(
                                    style: IconButton.styleFrom(
                                      backgroundColor: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      foregroundColor: Theme.of(context)
                                          .colorScheme
                                          .surface,
                                    ),
                                    tooltip: _sending
                                        ? 'Đang gửi…'
                                        : 'Gửi bình luận',
                                    onPressed:
                                        !_ready ||
                                            _sending ||
                                            _uncertain ||
                                            (list.failure != null &&
                                                accessRevoked(list.failure!))
                                        ? null
                                        : _send,
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    icon: const Icon(
                                      Icons.arrow_upward_rounded,
                                      size: 24,
                                    ),
                                  ),
                                ],
                              ),
                              if (_text.text.isNotEmpty)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      top: 4,
                                      right: 56,
                                    ),
                                    child: Text(
                                      '${Validators.wordCount(_text.text)}/500 từ',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
    if (widget.embedded) {
      if (widget.threadedPages) return body;
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 8, bottom: 4),
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Row(
                children: [
                  const SizedBox(width: 48),
                  Expanded(
                    child: Text(
                      'Bình luận',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng bình luận',
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.parentId == null ? 'Bình luận' : 'Phản hồi'),
      ),
      body: body,
    );
  }
}
