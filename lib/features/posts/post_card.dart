import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';
import '../../core/network/connection_monitor.dart';
import '../../core/widgets/app_network_image.dart';
import 'media_viewer.dart';
import 'post_detail_screen.dart';
import 'comments_screen.dart';
import 'comment_preview.dart';
import 'post_models.dart';
import 'post_author_link.dart';
import 'posts_repository.dart';
import 'post_comment_icon.dart';

class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.repository,
    required this.onChanged,
    required this.onUnavailable,
    this.onOpen,
    this.onAction,
    this.onComments,
    this.expanded = false,
  });
  final Post post;
  final PostsRepository repository;
  final ValueChanged<Post> onChanged;
  final VoidCallback onUnavailable;
  final VoidCallback? onOpen, onComments;
  final ValueChanged<String>? onAction;
  final bool expanded;
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  static const _likedColor = Color(0xFFEF3340);
  late Post _post = widget.post;
  late bool _expanded = widget.expanded;
  bool _busy = false, _reconcile = false;
  bool? _pendingLike;
  int _likeEpoch = 0;
  bool _openingComments = false;
  int _commentPreviewRevision = 0;
  bool _readingComments = false, _readCommentsAgain = false;
  final _cancel = CancelToken();
  String? _measuredContent;
  TextStyle? _measuredStyle;
  TextScaler? _measuredScaler;
  TextDirection? _measuredDirection;
  double? _measuredWidth;
  bool _textClipped = false;

  bool _needsExpansion(double width, TextStyle? style) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    if (_measuredContent != _post.content ||
        _measuredWidth != width ||
        _measuredStyle != style ||
        _measuredScaler != scaler ||
        _measuredDirection != direction) {
      final painter = TextPainter(
        text: TextSpan(text: _post.content, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 5,
        ellipsis: '…',
      )..layout(maxWidth: width);
      _textClipped = painter.didExceedMaxLines;
      painter.dispose();
      _measuredContent = _post.content;
      _measuredWidth = width;
      _measuredStyle = style;
      _measuredScaler = scaler;
      _measuredDirection = direction;
    }
    return _textClipped;
  }

  Widget _mediaTile(int index) {
    final media = _post.media[index];
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Material(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      MediaViewer(media: _post.media, initial: index),
                ),
              ),
              child: media.isVideo
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        if (media.thumbnail?.isNotEmpty == true)
                          AppNetworkImage(
                            url: media.thumbnail,
                            memCacheWidth: 1080,
                          ),
                        const Center(
                          child: Chip(
                            avatar: Icon(Icons.play_arrow_rounded),
                            label: Text('Xem video'),
                          ),
                        ),
                      ],
                    )
                  : media.type == 'IMAGE'
                  ? AppNetworkImage(
                      url: media.url,
                      memCacheWidth: 1080,
                      semanticLabel: 'Ảnh ${index + 1} trong bài viết',
                    )
                  : const Center(child: Text('Loại tệp chưa được hỗ trợ')),
            ),
          ),
        ),
        if (index == 3 && _post.media.length > 4)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  '+${_post.media.length - 4}',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(color: Colors.white),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  void didUpdateWidget(PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _openingComments = false;
      ++_likeEpoch;
      _busy = false;
      _reconcile = false;
      _pendingLike = null;
    }
    if (!identical(oldWidget.post, widget.post)) _post = widget.post;
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  final _reactionAnchor = GlobalKey();
  static const _reactions = {
    'LIKE': 'Thích',
    'LOVE': 'Yêu thích',
    'WOW': 'Wow',
  };

  Widget _badge(String type, double size) {
    if (type == 'WOW') {
      return SizedBox.square(
        dimension: size,
        child: FittedBox(
          child: const Text('😮', style: TextStyle(fontSize: 32, height: 1.15)),
        ),
      );
    }
    final love = type == 'LOVE';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: love
              ? const [Color(0xffff5270), Color(0xffe5002d)]
              : const [Color(0xff42acff), Color(0xff0866ff)],
        ),
      ),
      child: Icon(
        love ? Icons.favorite_rounded : Icons.thumb_up_alt_rounded,
        color: Colors.white,
        size: size * .64,
      ),
    );
  }

  void _showCounts() {
    final post = _post;
    final counts = post.reactionCounts;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tổng cộng ${post.reactCount} lượt cảm xúc',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              if (counts.isEmpty && post.reactCount > 0)
                const Text('Chưa có số liệu chi tiết cho từng cảm xúc.')
              else
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final entry in _reactions.entries)
                      Semantics(
                        label:
                            '${entry.value}: ${counts[entry.key] ?? (post.reactCount == 0 ? '0' : 'chưa có số liệu')}',
                        excludeSemantics: true,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(ctx)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _badge(entry.key, 28),
                              const SizedBox(width: 8),
                              Text(
                                '${counts[entry.key] ?? (post.reactCount == 0 ? 0 : '—')}',
                                key: ValueKey('count-${entry.key}'),
                                style: Theme.of(ctx).textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final counts = _post.reactionCounts;
    final types = _reactions.keys.where((k) => (counts[k] ?? 0) > 0).toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    if (types.isEmpty && _post.liked && _post.reactCount > 0) {
      types.add(_post.reaction!);
    }
    return IconButton(
      tooltip: 'Xem lượt cảm xúc',
      onPressed: _busy ? null : _showCounts,
      icon: types.isEmpty
          ? const Icon(Icons.insights_rounded, size: 21)
          : SizedBox(
              height: 24,
              width: 24 + 16.0 * (types.length - 1),
              child: Stack(
                children: [
                  for (var i = types.length - 1; i >= 0; i--)
                    Positioned(
                      left: i * 16.0,
                      child: Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Theme.of(context).scaffoldBackgroundColor,
                        ),
                        child: _badge(types[i], 21),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Future<void> _chooseReaction() async {
    final id = _post.id;
    final box = _reactionAnchor.currentContext!.findRenderObject() as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
    final y = origin.dy > MediaQuery.paddingOf(context).top + 78
        ? origin.dy - 72
        : origin.dy + box.size.height;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(origin.dx, y, 1, 1),
        Offset.zero & overlay.size,
      ),
      shape: const StadiumBorder(),
      menuPadding: EdgeInsets.zero,
      items: [
        PopupMenuItem<String>(
          enabled: false,
          padding: const EdgeInsets.all(5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in _reactions.entries)
                Semantics(
                  label: entry.value,
                  button: true,
                  selected: _post.reaction == entry.key,
                  child: IconButton(
                    key: ValueKey('pick-${entry.key}'),
                    padding: const EdgeInsets.all(5),
                    style: IconButton.styleFrom(
                      backgroundColor: _post.reaction == entry.key
                          ? Theme.of(context).colorScheme.secondaryContainer
                          : null,
                    ),
                    onPressed: () => Navigator.pop(context, entry.key),
                    icon: _badge(entry.key, 39),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    if (mounted && _post.id == id && choice != null) await _like(choice);
  }

  Future<void> _like([String? choice]) async {
    if (_busy) return;
    if (widget.repository.api.connection.status == ConnectionStatus.offline) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppFailure.offline.message)));
      return;
    }
    final userId = widget.repository.api.session.tokens?.userId;
    if (userId == null) return;
    final epoch = ++_likeEpoch;
    final postId = _post.id;
    bool current() =>
        mounted &&
        epoch == _likeEpoch &&
        widget.repository.api.session.tokens?.userId == userId;
    final original = _post.reaction;
    final type = choice ?? (_post.liked ? original! : 'LIKE');
    final desired = original == type ? null : type;
    final desiredLike = desired != null;
    final checking = _reconcile;
    var writeStarted = false;
    setState(() {
      _busy = true;
      _pendingLike = _reconcile ? null : desiredLike;
    });
    try {
      final fresh = await widget.repository.get(postId, cancel: _cancel);
      if (!current()) return;
      if (_reconcile) {
        setState(() {
          _post = fresh;
          _reconcile = false;
        });
        widget.onChanged(fresh);
        return;
      }
      // An old cached card may predate a successful write with a lost response.
      // Read before toggling, so another attempt cannot undo that write.
      if (fresh.reaction == desired || fresh.reaction != original) {
        setState(() => _post = fresh);
        widget.onChanged(fresh);
        return;
      }
      setState(() => _post = fresh);
      writeStarted = true;
      final reaction = await widget.repository.react(
        postId,
        type,
        cancel: _cancel,
      );
      if (!current()) return;
      setState(() => _post = fresh.withReaction(reaction));
      widget.onChanged(_post);
    } on AppFailure catch (error) {
      if (!mounted || !current()) return;
      if (accessRevoked(error)) widget.onUnavailable();
      // A failed preflight GET has not toggled anything. Only an ambiguous
      // write needs a subsequent read before allowing another toggle.
      _reconcile = checking || (writeStarted && uncertainWrite(error));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _reconcile
                ? 'Chưa rõ kết quả. Bấm “Kiểm tra lượt thích”.'
                : error.message,
          ),
        ),
      );
    } finally {
      if (mounted && epoch == _likeEpoch) {
        setState(() {
          _busy = false;
          _pendingLike = null;
        });
      }
    }
  }

  Future<void> _comments() async {
    if (_openingComments) return;
    _openingComments = true;
    final postId = _post.id;
    final user = widget.repository.api.session.tokens?.userId;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          id: postId,
          initial: _post,
          onChanged: (post) {
            if (!mounted ||
                _post.id != postId ||
                widget.repository.api.session.tokens?.userId != user) {
              return;
            }
            setState(() => _post = post);
            widget.onChanged(post);
          },
          onUnavailable: widget.onUnavailable,
          onCommentDeleted: (_) {
            if (mounted) setState(() => _commentPreviewRevision++);
          },
        ),
      ),
    );
    _openingComments = false;
    if (!mounted || _post.id != postId) return;
    await _refreshCommentCount();
  }

  Future<void> _refreshCommentCount() async {
    if (_readingComments) {
      _readCommentsAgain = true;
      return;
    }
    _readingComments = true;
    final id = _post.id;
    final user = widget.repository.api.session.tokens?.userId;
    bool current() =>
        mounted &&
        _post.id == id &&
        widget.repository.api.session.tokens?.userId == user;
    try {
      do {
        _readCommentsAgain = false;
        try {
          final latest = await widget.repository.get(id, cancel: _cancel);
          if (!current()) return;
          // A count refresh must not overwrite a concurrent Like confirmation.
          setState(() => _post = _post.withCommentCount(latest.commentCount));
          widget.onChanged(_post);
        } on AppFailure catch (error) {
          if (current() && accessRevoked(error)) widget.onUnavailable();
        }
      } while (_readCommentsAgain && current());
    } finally {
      _readingComments = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bodyStyle = theme.textTheme.bodyLarge?.copyWith(height: 1.36);
    final tint = switch (_post.reaction) {
      'WOW' => Colors.orange,
      'LIKE' => Colors.blue,
      _ => _likedColor,
    };
    final liked = _pendingLike ?? _post.liked;
    final total =
        (_post.reactCount +
                (liked == _post.liked
                    ? 0
                    : liked
                    ? 1
                    : -1))
            .clamp(0, _post.reactCount + 1);
    return GestureDetector(
      onTap: widget.onOpen,
      behavior: HitTestBehavior.translucent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PostAuthorLink(
                author: _post.author,
                child: SizedBox(
                  width: 44,
                  height: 48,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: AppAvatar(
                      imageUrl: _post.author.avatar,
                      name: _post.author.name,
                      size: 40,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: PostAuthorLink(
                            author: _post.author,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                _post.author.name.isEmpty
                                    ? 'Người dùng'
                                    : _post.author.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.25,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (PostVisibility.fromValue(_post.visibility)
                            case final mode?)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Tooltip(
                              message: mode.label,
                              child: Icon(
                                switch (mode) {
                                  PostVisibility.public => Icons.public,
                                  PostVisibility.friends =>
                                    Icons.people_outline,
                                  PostVisibility.onlyMe => Icons.lock_outline,
                                },
                                size: 14,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        if (_post.createdAt != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Tooltip(
                              message: postTime(_post.createdAt),
                              child: Text(
                                _shortTime(_post.createdAt!),
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ),
                        if (widget.onOpen != null)
                          SizedBox(
                            width: 36,
                            height: 32,
                            child: PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              tooltip: 'Tùy chọn bài viết',
                              onSelected: (action) {
                                if (action == 'details') {
                                  widget.onOpen?.call();
                                } else {
                                  widget.onAction?.call(action);
                                }
                              },
                              itemBuilder: (_) {
                                final owner =
                                    _post.author.id?.toString() ==
                                    widget
                                        .repository
                                        .api
                                        .session
                                        .tokens
                                        ?.userId;
                                return [
                                  const PopupMenuItem(
                                    value: 'details',
                                    child: Text('Xem chi tiết bài viết'),
                                  ),
                                  if (widget.onAction != null) ...[
                                    if (_post.type ==
                                            'QUESTION_APPROVED_NOTIFICATION' &&
                                        _post.canEditLecturerNote)
                                      PopupMenuItem(
                                        value: 'lecturer-note',
                                        child: Text(
                                          _post.lecturerNote.isEmpty
                                              ? 'Thêm ghi chú giảng viên'
                                              : 'Sửa ghi chú giảng viên',
                                        ),
                                      ),
                                    if (owner && _post.type == 'SOCIAL_POST')
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Sửa bài viết'),
                                      ),
                                    if (owner)
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Xóa bài viết'),
                                      ),
                                    if (!owner)
                                      const PopupMenuItem(
                                        value: 'report',
                                        child: Text('Báo cáo bài viết'),
                                      ),
                                  ],
                                ];
                              },
                              icon: const Icon(Icons.more_horiz, size: 21),
                            ),
                          ),
                      ],
                    ),
                    if (_post.content.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      if (_expanded)
                        Text(_post.content, style: bodyStyle)
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final clipped = _needsExpansion(
                              constraints.maxWidth,
                              bodyStyle,
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _post.content,
                                  style: bodyStyle,
                                  maxLines: 5,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (clipped)
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _expanded = true),
                                    child: const Text('Xem thêm'),
                                  ),
                              ],
                            );
                          },
                        ),
                    ],
                    if (_post.subject.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.school_outlined,
                              size: 15,
                              color: theme.colorScheme.secondary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _post.subject,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.secondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_post.media.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      if (_post.media.length == 1)
                        AspectRatio(aspectRatio: 16 / 10, child: _mediaTile(0))
                      else
                        AspectRatio(
                          aspectRatio: _post.media.length == 2 ? 2 : 1,
                          child: GridView.builder(
                            padding: EdgeInsets.zero,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 4,
                                  mainAxisSpacing: 4,
                                ),
                            itemCount: _post.media.length.clamp(0, 4),
                            itemBuilder: (_, index) => _mediaTile(index),
                          ),
                        ),
                    ],
                    if (_post.lecturerNote.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Ghi chú giảng viên: ${_post.lecturerNote}',
                          ),
                        ),
                      ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            children: [
                              Tooltip(
                                message: _reconcile
                                    ? 'Kiểm tra lượt thích'
                                    : liked
                                    ? switch (_post.reaction) {
                                        'LOVE' => 'Đã yêu thích',
                                        'WOW' => 'Đã thả Wow',
                                        _ => 'Đã thích',
                                      }
                                    : 'Thích',
                                triggerMode: TooltipTriggerMode.manual,
                                child: TextButton.icon(
                                  key: _reactionAnchor,
                                  onPressed: _busy ? null : () => _like(),
                                  onLongPress: _busy || _reconcile
                                      ? null
                                      : _chooseReaction,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(48, 44),
                                    foregroundColor: liked
                                        ? tint
                                        : theme.colorScheme.onSurface,
                                    disabledForegroundColor: liked
                                        ? tint
                                        : theme.colorScheme.onSurface,
                                  ),
                                  icon: liked && _post.reaction == 'WOW'
                                      ? _badge('WOW', 22)
                                      : Icon(
                                          !liked
                                              ? Icons.thumb_up_alt_outlined
                                              : _post.reaction == 'LOVE'
                                              ? Icons.favorite_rounded
                                              : Icons.thumb_up_alt_rounded,
                                          color: liked
                                              ? (_post.reaction == 'LOVE'
                                                    ? _likedColor
                                                    : const Color(0xff1685ff))
                                              : null,
                                          size: 21,
                                        ),
                                  label: Text(
                                    '$total',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              ),
                              Tooltip(
                                message: 'Bình luận',
                                child: TextButton.icon(
                                  onPressed: widget.onComments ?? _comments,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(48, 44),
                                    foregroundColor:
                                        theme.colorScheme.onSurface,
                                  ),
                                  icon: const PostCommentIcon(),
                                  label: Text(
                                    '${_post.commentCount}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _summary(context),
                      ],
                    ),
                    if (!widget.expanded && _post.commentCount > 0)
                      CommentPreview(
                        key: ValueKey(
                          'post-preview-${_post.id}-${_post.commentCount}-$_commentPreviewRevision',
                        ),
                        postId: _post.id,
                        onOpen: (comment) async {
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => CommentsScreen(
                                postId: _post.id,
                                postAuthorId: _post.author.id,
                                parentId: comment.id,
                                parentComment: comment,
                                threadedPages: true,
                                onMutation: _refreshCommentCount,
                                onCommentDeleted: (_) {
                                  if (mounted) {
                                    setState(() => _commentPreviewRevision++);
                                  }
                                },
                              ),
                            ),
                          );
                          if (mounted) _refreshCommentCount();
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _shortTime(DateTime date) {
    final elapsed = DateTime.now().difference(date);
    if (elapsed.isNegative || elapsed.inMinutes < 1) return 'Vừa xong';
    if (elapsed.inHours < 1) return '${elapsed.inMinutes} phút';
    if (elapsed.inDays < 1) return '${elapsed.inHours} giờ';
    if (elapsed.inDays < 7) return '${elapsed.inDays} ngày';
    return '${date.toLocal().day}/${date.toLocal().month}';
  }
}
