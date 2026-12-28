import '../../../app/reconnect.dart';
import '../../../core/network/connection_monitor.dart';

import 'package:flutter/material.dart';

import 'dart:async';

import 'package:dio/dio.dart' as net;

import 'widgets/gif_picker_sheet.dart';

import 'package:image_picker/image_picker.dart';

import '../../../app/app_scope.dart';
import '../../profile/profile_models.dart';
import '../../relationships/social_scope.dart';
import '../../relationships/social_models.dart';
import '../../relationships/social_repository.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/app_states.dart';
import '../controllers/chat_detail_controller.dart';
import '../controllers/chat_inbox_session.dart';
import '../data/chat_repository.dart';
import '../data/chat_attachment_store.dart';
import '../models/chat_message.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/chat_message_bubble.dart';

class ChatDetailScreen extends StatefulWidget {
  const ChatDetailScreen({
    super.key,
    this.conversationId,
    this.partnerName,
    this.partnerAvatarUrl,
    this.isBlocked = false,
  });

  final String? conversationId;
  final String? partnerName;
  final String? partnerAvatarUrl;
  final bool isBlocked;

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen>
    with WidgetsBindingObserver, Reconnect<ChatDetailScreen> {
  @override
  void onReconnect() {
    if (_controller?.ready == true) {
      _controller?.reconnect();
      _checkBlock();
    }
  }

  ChatDetailController? _controller;
  ChatRepository? _repository;
  bool _invalidArguments = false;
  final _scrollController = ScrollController();
  final _inputFocus = FocusNode();
  double _replyDrag = 0;
  Offset? _swipeStart;
  bool _atLatest = false;
  void _finishSwipe(PointerUpEvent event) {
    final start = _swipeStart;
    _swipeStart = null;
    if (start == null) return;
    final dy = event.position.dy - start.dy;
    if (dy.abs() < 48 ||
        dy.abs() < 1.5 * (event.position.dx - start.dx).abs()) {
      return;
    }
    if (dy > 0 || _atLatest) {
      _keyboard(dy.sign);
    }
  }

  void _reply(ChatMessage message) {
    if (_isBlocked || _controller?.canCompose != true) return;
    _controller!.selectReply(message);
    _inputFocus.requestFocus();
  }

  void _keyboard(double velocity) {
    if (velocity > 0) {
      _inputFocus.unfocus();
    }
    if (velocity < 0 && !_isBlocked && _controller?.canCompose == true) {
      _inputFocus.requestFocus();
    }
  }

  bool _initialized = false;

  late String _convId;
  late String _pName;
  String? _pAvatar;
  Timer? _blockTimer;
  String? _expanded;
  bool get _offline =>
      _repository?.api.connection.status == ConnectionStatus.offline;
  bool _isBlocked = false, _mine = false, _checking = false;
  String? _partner;
  SocialRepository? _socialRepo;
  void _resolvePartner() {
    if (_partner != null || !mounted) return;
    final controller = _controller!;
    for (final m in controller.messages) {
      if (m.senderId != controller.userId &&
          (int.tryParse(m.senderId) ?? 0) > 0) {
        _partner = m.senderId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _checkBlock();
        });
        break;
      }
    }
  }

  Future<void> _checkBlock() async {
    final id = _partner;
    final repo = _socialRepo;
    if (repo == null || id == null || _checking) return;
    setState(() => _checking = true);
    try {
      final own = await repo.blocksUser(id);
      final stats = own ? null : await repo.stats(id);
      final blocked = own || stats?.blocked == true;
      if (mounted &&
          repo.lease.active &&
          stats?.blocked == false &&
          (_isBlocked || _controller?.accessDenied == true)) {
        unawaited(_controller?.reconnect());
      }
      if (mounted && repo.lease.active) {
        setState(() {
          _mine = own;
          _isBlocked = blocked;
        });
      }
    } catch (_) {
      // Generic failures cannot establish which user blocked the other.
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _unblock() async {
    final repo = _socialRepo!;
    final id = _partner!;
    if (repo.lease.owner.busy) return;
    try {
      await repo.lease.owner.mutate(
        () => repo.change(SocialAction.unblock, id),
        unblockedUserId: id,
      );
      if (mounted) {
        await _checkBlock();
        if (mounted) await _controller?.reconnect();
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;

      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map<String, dynamic>) {
        _partner = args["partnerId"]?.toString();
        _convId =
            widget.conversationId ?? args['conversationId']?.toString() ?? '';
        _pName =
            widget.partnerName ?? args['partnerName'] as String? ?? 'Bạn học';
        _pAvatar =
            widget.partnerAvatarUrl ?? args['partnerAvatarUrl'] as String?;
        _isBlocked = widget.isBlocked || (args['isBlocked'] == true);
      } else {
        _convId = widget.conversationId ?? '';
        _pName = widget.partnerName ?? 'Bạn học';
        _pAvatar = widget.partnerAvatarUrl;
        _isBlocked = widget.isBlocked;
      }

      if (!RegExp(r'^[1-9][0-9]*$').hasMatch(_convId)) {
        _invalidArguments = true;
        return;
      }
      WidgetsBinding.instance.addObserver(this);
      final deps = AppScope.of(context);
      final userId = deps.session.tokens?.userId ?? 'anonymous';
      final inbox = ChatInboxScope.maybeOf(context);

      final repository = ChatRepository(
        api: deps.api,
        cache: deps.cache,
        mediaUploadService: deps.mediaUpload,
        privateStore: deps.drafts,
        stompClient: inbox?.socketLease(),
        wsUrl: Uri.parse(deps.config.normalizedBaseUrl)
            .resolve('ws')
            .replace(scheme: 'wss')
            .toString(),
      );
      _repository = repository;
      if (_partner == null) {
        unawaited(
          repository.knownPartner(_convId).then((id) {
            if (!mounted || id == null || _partner != null) return;
            setState(() => _partner = id);
            _checkBlock();
          }),
        );
      }
      final changes = SocialScope.maybeOf(context);
      if (changes != null) {
        _socialRepo = SocialRepository(api: deps.api, lease: changes.lease());
      }
      _checkBlock();

      _controller =
          ChatDetailController(
              repository: repository,
              draftStore: deps.drafts,
              userId: userId,
              currentUserName: 'Tôi',
              conversationId: _convId,
              partnerName: _pName,
              partnerAvatarUrl: _pAvatar,
              readMarker: inbox == null
                  ? null
                  : () => inbox.readMarker(_convId),
              isCurrent: () => repository.isActive,
            )
            ..addListener(_resolvePartner)
            ..initialize();

      _scrollController.addListener(_onScroll);
      _blockTimer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (mounted &&
            (_isBlocked || _controller?.accessDenied == true) &&
            !_offline &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            ModalRoute.of(context)?.isCurrent == true) {
          _checkBlock();
        }
      });
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _controller?.loadEarlierMessages();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _blockTimer?.cancel();
    _inputFocus.dispose();
    _scrollController.dispose();
    _controller?.dispose();
    _socialRepo?.dispose();
    _repository?.dispose();
    super.dispose();
  }

  void _showLatestMessages() {
    if (mounted && _scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller?.reconnect());
      _checkBlock();
    }
    if (state == AppLifecycleState.paused) _controller?.pause();
  }

  bool _loadingGif = false;
  Future<void> _pickGif() async {
    final chat = _controller;
    if (_loadingGif || chat == null || !chat.canCompose || _isBlocked) return;
    final url = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const GifPickerSheet(),
    );
    if (!mounted ||
        url == null ||
        !isGifUrl(url) ||
        chat != _controller ||
        !chat.canCompose ||
        _isBlocked) {
      return;
    }
    _loadingGif = true;
    final client = net.Dio(
      net.BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 12),
        followRedirects: false,
      ),
    );
    try {
      final response = await client.get<net.ResponseBody>(
        url,
        options: net.Options(responseType: net.ResponseType.stream),
      );
      if (!mounted || chat != _controller || !chat.canCompose || _isBlocked) {
        return;
      }
      await chat.sendGiphy(
        url,
        response.data!.stream,
        stillCurrent: () => mounted && chat == _controller && !_isBlocked,
      );
      if (mounted) _showLatestMessages();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is AppFailure
                  ? e.message
                  : 'Không tải được GIF. Vui lòng thử lại.',
            ),
          ),
        );
      }
    } finally {
      client.close(force: true);
      _loadingGif = false;
    }
  }

  Future<void> _pickAndSendImage() async {
    if (_controller?.canCompose != true) return;
    final source = await showModalBottomSheet<Object>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Chọn ảnh từ thư viện'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.gif_box_outlined),
              title: const Text('GIF từ GIPHY'),
              onTap: () => Navigator.pop(ctx, 'gif'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Chụp ảnh từ máy ảnh'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null || !mounted) return;

    try {
      if (source == 'gif') {
        await _pickGif();
        return;
      }
      final picker = ImagePicker();
      final files = source == ImageSource.gallery
          ? await picker.pickMultiImage(requestFullMetadata: false)
          : [
              ?await picker.pickImage(
                source: ImageSource.camera,
                maxWidth: 1920,
                maxHeight: 1920,
                imageQuality: 85,
              ),
            ];
      for (final picked in files) {
        if (!mounted || _isBlocked) return;
        final path = await ChatAttachmentStore.keep(
          picked.path,
          _controller!.userId,
          preserve: _controller!.messages
              .expand((m) => m.mediaUrls)
              .where((path) => !path.startsWith('https://'))
              .toSet(),
        );
        if (mounted && !_isBlocked) {
          await _controller?.sendImageMessage(path);
          _showLatestMessages();
        }
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể truy cập hình ảnh trên thiết bị.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_invalidArguments) {
      return const Scaffold(
        body: SafeArea(
          child: AppErrorState(message: 'Hội thoại không hợp lệ.'),
        ),
      );
    }
    final controller = _controller;
    if (controller == null) {
      return const Scaffold(
        body: SafeArea(child: AppLoadingState(message: 'Đang tải…')),
      );
    }

    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([controller, _repository?.api.connection]),
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: InkWell(
              onTap: _partner == null
                  ? () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Chưa có thông tin người nhận để mở hồ sơ.',
                        ),
                      ),
                    )
                  : () async {
                      await Navigator.pushNamed(
                        context,
                        ProfileRoutes.user,
                        arguments: _partner,
                      );
                      if (mounted) await _checkBlock();
                    },
              child: Row(
                children: [
                  AppAvatar(imageUrl: _pAvatar, name: _pName, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _pName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (controller.isPartnerTyping)
                          Text(
                            'Đang soạn tin…',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: Column(
            children: [
              if (!_offline &&
                  !controller.accessDenied &&
                  controller.errorMessage != null &&
                  controller.messages.isNotEmpty)
                MaterialBanner(
                  content: Text(controller.errorMessage!),
                  actions: [
                    TextButton(
                      onPressed: controller.isLoading
                          ? null
                          : controller.reconnect,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              if (controller.isDeleting) const AppLoadingLine(),
              // Khu vực danh sách tin nhắn
              Expanded(
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    _swipeStart = event.position;
                    _atLatest =
                        !_scrollController.hasClients ||
                        _scrollController.offset <= 1;
                  },
                  onPointerCancel: (_) => _swipeStart = null,
                  onPointerUp: _finishSwipe,
                  child: _buildMessagesArea(context, controller),
                ),
              ),

              // Chỉ báo Typing ở góc dưới nếu đối phương đang soạn
              if (controller.isPartnerTyping)
                Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      AppAvatar(imageUrl: _pAvatar, name: _pName, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$_pName đang soạn tin nhắn…',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Nếu đang bị chặn thì hiện banner cảnh báo, ngược lại hiện thanh chat input
              if (_isBlocked || controller.accessDenied)
                Container(
                  width: double.infinity,
                  color: theme.colorScheme.errorContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.block,
                        color: theme.colorScheme.onErrorContainer,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _isBlocked
                              ? (_mine
                                    ? 'Bạn đã chặn người này'
                                    : 'Bạn đã bị chặn')
                              : controller.errorMessage ?? 'Bạn không có quyền gửi tin nhắn trong cuộc trò chuyện này.',
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (_mine)
                        TextButton(
                          onPressed: _unblock,
                          child: const Text("Bỏ chặn"),
                        ),
                    ],
                  ),
                )
              else ...[
                if (controller.replyTarget case final target?)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.reply),
                    title: Text(
                      target.isMine(controller.userId)
                          ? 'Trả lời chính mình'
                          : 'Trả lời ${target.senderName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      target.content.isNotEmpty ? target.content : 'Hình ảnh',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: 'Hủy trả lời',
                      icon: const Icon(Icons.close),
                      onPressed: () => controller.selectReply(null),
                    ),
                  ),
                Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    _atLatest = true;
                    _swipeStart = event.position;
                  },
                  onPointerCancel: (_) => _swipeStart = null,
                  onPointerUp: _finishSwipe,
                  child: ChatInputBar(
                    focusNode: _inputFocus,
                    enabled: !_checking && controller.canCompose,
                    initialText: controller.draftText,
                    onTextChanged: controller.onTextChanged,
                    onSendText: (text) async {
                      final accepted = await controller.sendTextMessage(text);
                      if (accepted) _showLatestMessages();
                      return accepted;
                    },
                    onPickGif: _pickGif,
                    onPickImage: _pickAndSendImage,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildMessagesArea(
    BuildContext context,
    ChatDetailController controller,
  ) {
    final messages = controller.visibleMessages;

    if (controller.isLoading && messages.isEmpty) {
      return const AppLoadingState(message: 'Đang tải…');
    }

    if (messages.isEmpty && (_offline || controller.accessDenied)) {
      return const SizedBox.shrink();
    }
    if (controller.errorMessage != null && messages.isEmpty) {
      return AppErrorState(
        message: controller.errorMessage!,
        onRetry: () => controller.fetchFirstPage(),
      );
    }

    if (messages.isEmpty) {
      return const AppEmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Chưa có tin nhắn',
        message: 'Hãy gửi lời chào để bắt đầu cuộc trò chuyện!',
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      reverse: true,
      itemCount: messages.length + (controller.hasNext ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == messages.length) {
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: TextButton(
                onPressed: controller.isLoadingEarlier
                    ? null
                    : controller.loadEarlierMessages,
                child: Text(
                  controller.isLoadingEarlier ? 'Đang tải…' : 'Tải tin nhắn cũ',
                ),
              ),
            ),
          );
        }

        final message = messages[index];
        final older = index + 1 < messages.length ? messages[index + 1] : null;
        final newer = index > 0 ? messages[index - 1] : null;
        bool grouped(ChatMessage? other) =>
            other != null &&
            other.senderId == message.senderId &&
            other.createdAt.difference(message.createdAt).abs() <
                const Duration(minutes: 3);
        final startsSection =
            older == null ||
            !DateUtils.isSameDay(
              message.createdAt.toLocal(),
              older.createdAt.toLocal(),
            ) ||
            message.createdAt.difference(older.createdAt).abs() >=
                const Duration(minutes: 15);
        final isMine = message.isMine(controller.userId);
        final latestSeen =
            isMine &&
            message.isRead &&
            !messages
                .take(index)
                .any((m) => m.isMine(controller.userId) && m.isRead);
        final localTime = message.createdAt.toLocal();
        final now = DateTime.now();
        final days = DateTime.utc(now.year, now.month, now.day)
            .difference(
              DateTime.utc(localTime.year, localTime.month, localTime.day),
            )
            .inDays;
        final prefix = switch (days) {
          0 => '',
          1 => 'Hôm qua · ',
          >= 2 && < 7 =>
            "${const ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'][localTime.weekday - 1]} · ",
          _ =>
            "${localTime.day} thg ${localTime.month}${now.year == localTime.year ? '' : ' ${localTime.year}'} · ",
        };
        final dateLabel =
            "$prefix${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}";
        return Column(
          children: [
            if (startsSection)
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 10),
                child: Text(
                  dateLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(
                () => _expanded = _expanded == message.clientMsgId
                    ? null
                    : message.clientMsgId,
              ),
              onHorizontalDragStart: (_) => _replyDrag = 0,
              onHorizontalDragUpdate: (event) =>
                  _replyDrag += event.primaryDelta ?? 0,
              onHorizontalDragEnd: (_) {
                if (_replyDrag > 48 &&
                    !message.revoked &&
                    message.messageId.isNotEmpty) {
                  _reply(message);
                }
              },
              onLongPress:
                  message.revoked ||
                      message.messageId.isEmpty ||
                      controller.isDeleting
                  ? null
                  : () => _showMessageActions(message),
              child: ChatMessageBubble(
                message: message,
                currentUserId: controller.userId,
                onRetry: () => controller.retryFailedMessage(message),
                showAvatar: !grouped(newer),
                showTime: _expanded == message.clientMsgId,
                gallery: () => messages.reversed
                    .where((m) => !m.revoked && !m.hidden)
                    .expand((m) => m.mediaUrls)
                    .where((u) => u.isNotEmpty)
                    .toList(),
                showStatus:
                    isMine &&
                    (message.status != MessageStatus.sent || latestSeen),
                groupedWithOlder: grouped(older),
                groupedWithNewer: grouped(newer),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showMessageActions(ChatMessage message) async {
    final controller = _controller;
    if (controller == null || controller.isDeleting) return;
    final scope = await showModalBottomSheet<MessageDeleteScope>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_isBlocked && controller.canCompose)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Trả lời'),
                onTap: () {
                  Navigator.pop(context);
                  _reply(message);
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Xóa ở phía tôi'),
              onTap: () => Navigator.pop(context, MessageDeleteScope.me),
            ),
            if (message.isMine(controller.userId))
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('Thu hồi với mọi người'),
                onTap: () =>
                    Navigator.pop(context, MessageDeleteScope.everyone),
              ),
          ],
        ),
      ),
    );
    if (!mounted || scope == null) return;
    final everyone = scope == MessageDeleteScope.everyone;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(everyone ? 'Thu hồi tin nhắn?' : 'Xóa tin nhắn?'),
        content: Text(
          everyone
              ? 'Tin nhắn sẽ được thu hồi với mọi người trong cuộc trò chuyện.'
              : 'Tin nhắn chỉ bị xóa ở phía bạn. Người còn lại vẫn có thể xem.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(everyone ? 'Thu hồi' : 'Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final success = await controller.deleteMessage(message, scope);
    if (!mounted || !success) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          everyone ? 'Đã thu hồi tin nhắn.' : 'Đã xóa tin nhắn ở phía bạn.',
        ),
      ),
    );
  }
}
