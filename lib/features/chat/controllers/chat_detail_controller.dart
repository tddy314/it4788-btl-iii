import 'dart:async';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/storage/draft_store.dart';
import '../data/chat_repository.dart';
import '../data/chat_attachment_store.dart';
import '../data/chat_changes.dart';
import '../models/chat_event.dart';
import '../models/chat_message.dart';
import '../data/stomp_client.dart';
import '../utils/chat_emote_converter.dart';

class ChatDetailController extends ChangeNotifier {
  ChatDetailController({
    required this.repository,
    required this.draftStore,
    required this.userId,
    required this.currentUserName,
    required this.conversationId,
    required this.partnerName,
    this.partnerAvatarUrl,
    this.readMarker,
    bool Function()? isCurrent,
    this.ackTimeout = const Duration(seconds: 15),
    this.sendRefreshDelay = const Duration(milliseconds: 250),
  }) : _isCurrent = isCurrent ?? (() => true);
  final ChatRepository repository;
  final DraftStore draftStore;
  final String userId, currentUserName, conversationId, partnerName;
  final String? partnerAvatarUrl;
  final Future<String?> Function()? readMarker;
  final bool Function() _isCurrent;
  final Duration ackTimeout;
  final Duration sendRefreshDelay;
  List<ChatMessage> _messages = [];
  bool _isLoading = false, _isLoadingEarlier = false, _isPartnerTyping = false;
  bool _disposed = false,
      _ready = false,
      _accessDenied = false,
      _reconnecting = false;
  int _generation = 0;
  String? _errorMessage, _after;
  bool _hasNext = false;
  String _draftText = '';
  final _acks = <String, Timer>{};
  final _sending = <String>{};
  final _deleting = <String>{};
  final _pendingDeletes = <String, MessageDeleteScope>{};
  final _revocations = <String, ChatMessage>{};
  void _recall(ChatMessage m) {
    _revocations[m.messageId] = ChatMessage.fromJson({
      ...m.toJson(),
      'revoked': true,
    });
    if (_revocations.length > 200) _revocations.remove(_revocations.keys.first);
  }

  final _removed = <String>{};
  BigInt? _partnerReadThrough, _pendingRead, _sentRead;
  bool _readVisible = true;
  int _deleteEpoch = 0;
  int? _historyEpoch;
  final _freshHistoryIds = <String>{};
  bool get isDeleting => _deleting.isNotEmpty;
  final _uploadCancel = CancelToken();
  Timer? _typingTimer, _typingDebounce, _sentHistoryTimer;
  bool _sentHistoryQueued = false;
  StreamSubscription<StompConnectionState>? _socketStates;
  Future<void> _draftWrites = Future.value();
  bool _draftDurable = true;
  bool get _active => !_disposed && _isCurrent();
  bool get ready => _ready;
  bool _relationshipBlocked = false;
  void setRelationshipBlocked(bool value) {
    if (!_active || _relationshipBlocked == value) return;
    _relationshipBlocked = value;
    if (value) {
      _typingDebounce?.cancel();
      _replyTarget = null;
    }
    notifyListeners();
  }

  bool get canCompose =>
      _active && _ready && !_accessDenied && !_relationshipBlocked;
  bool get accessDenied => _accessDenied;
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  // Keep uncorrelated attempts durable, but show their state once outside history.
  List<ChatMessage> get visibleMessages => [
    ..._messages.where(
      (m) => m.messageId.isNotEmpty || m.status == MessageStatus.failed,
    ),
    if (!_accessDenied) ..._revocations.values,
  ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  bool get hasUnconfirmedSends =>
      _outbox.any((m) => m.status == MessageStatus.unconfirmed);
  bool get hasSendingMessages =>
      _outbox.any((m) => m.status == MessageStatus.sending);
  bool get isLoading => _isLoading;
  bool get isLoadingEarlier => _isLoadingEarlier;
  bool get isPartnerTyping => _isPartnerTyping;
  String? get errorMessage => _errorMessage;
  bool get hasNext => _hasNext;
  String get draftText => _draftText;
  String get _draftKey => 'chat_draft_$conversationId';
  void _notify() {
    if (_active) notifyListeners();
  }

  List<ChatMessage> get _outbox =>
      _messages.where((m) => m.messageId.isEmpty).toList();

  void _boundMessages() {
    final pending = _outbox;
    // Bound old uncertain receipts separately from active writes.
    final old = pending
        .where(
          (m) =>
              m.status == MessageStatus.unconfirmed &&
              !_sending.contains(m.clientMsgId),
        )
        .skip(10)
        .toList();
    pending.removeWhere(old.contains);
    final confirmed = _messages.where((m) => m.messageId.isNotEmpty).toList()
      ..sort((a, b) {
        final date = b.createdAt.compareTo(a.createdAt);
        if (date != 0) return date;
        return (BigInt.tryParse(b.messageId) ?? BigInt.zero).compareTo(
          BigInt.tryParse(a.messageId) ?? BigInt.zero,
        );
      });
    _messages = [
      ...pending,
      ...confirmed.take((200 - pending.length).clamp(0, 200)),
    ];
  }

  Future<void> initialize() async {
    try {
      final draft = await draftStore.read(userId: userId, name: _draftKey);
      if (!_active) return;
      _draftText = draft?['text'] is String ? draft!['text'] as String : '';
      final deletes = draft?['pending_deletes'];
      if (deletes is Map) {
        for (final entry in deletes.entries.take(10)) {
          final id = entry.key.toString();
          final scope = MessageDeleteScope.values
              .where((s) => s.wire == entry.value)
              .firstOrNull;
          if ((int.tryParse(id) ?? 0) > 0 && scope != null) {
            _pendingDeletes[id] = scope;
          }
        }
      }
      final outbox = (draft?['outbox'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromCache)
          .toList();
      final cached = await repository.loadCachedMessages(
        userId: userId,
        conversationId: conversationId,
      );
      try {
        final marker = readMarker != null
            ? await readMarker!()
            : (await draftStore.read(
                userId: userId,
                name: 'chat.read-marker.v1/$conversationId',
              ))?['message_id']?.toString();
        if (!_active) return;
        if (marker != null) _rememberPartnerRead(marker);
      } catch (_) {
        /* Receipt cache cannot block history. */
      }
      if (!_active) return;
      final byId = <String, ChatMessage>{};
      for (final m in [...?cached, ...outbox]) {
        if (m.revoked) continue;
        byId[m.messageId.isEmpty ? 'local:${m.clientMsgId}' : m.messageId] = m;
      }
      _messages = byId.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      for (final m in _messages) {
        if (m.isMine(userId) && m.isRead) _rememberPartnerRead(m.messageId);
      }
      _messages = _messages.map((m) {
        final id = BigInt.tryParse(m.messageId);
        return m.isMine(userId) &&
                id != null &&
                _partnerReadThrough != null &&
                id <= _partnerReadThrough!
            ? m.copyWith(isRead: true)
            : m;
      }).toList();
      _boundMessages();
    } catch (_) {
      if (_active) {
        _errorMessage =
            'Không đọc được bản lưu hội thoại. Đang thử tải dữ liệu mới.';
      }
    }
    if (!_active) return;
    _ready = true;
    _notify();
    _setupRealtimeListeners();
    await reconnect();
  }

  Timer? _socketRetry;
  void _setupRealtimeListeners() {
    final stomp = repository.stomp;
    if (stomp == null || !_active) return;
    stomp.subscribe('/user/queue/messages', _onEvent);
    _socketStates = stomp.stateStream.listen((state) {
      if (!_active) return;
      if (state == StompConnectionState.disconnected) {
        _sentRead = null;
        if (_readVisible && !_accessDenied && !_reconnecting) {
          _socketRetry?.cancel();
          _socketRetry = Timer(const Duration(seconds: 3), () {
            if (_active &&
                _readVisible &&
                !_accessDenied &&
                !stomp.isConnected) {
              unawaited(reconnect());
            }
          });
        }
        for (final m in _outbox.where(
          (m) => m.status == MessageStatus.sending,
        )) {
          _setStatus(m.clientMsgId, MessageStatus.unconfirmed);
        }
        _errorMessage =
            stomp.lastError ??
            'Kết nối trò chuyện đã ngắt. Hãy tải lại để kết nối.';
        unawaited(_persist());
        _notify();
      } else if (state == StompConnectionState.connected) {
        _flushRead();
      }
    });
  }

  Future<void> reconnect() async {
    if (!_active) return;
    _socketRetry?.cancel();
    _readVisible = true;
    if (_reconnecting) return;
    _reconnecting = true;
    try {
      // This GET also lets ApiClient refresh an expired access token safely.
      await fetchFirstPage(showLoading: _messages.isEmpty);
      if (!_active || !_readVisible || _accessDenied) return;
      await repository.stomp?.connect();
      _flushRead();
      if (_active && repository.stomp?.isConnected == false) {
        _errorMessage =
            repository.stomp?.lastError ??
            'Chưa kết nối được trò chuyện. Hãy thử lại.';
      }
    } finally {
      _reconnecting = false;
      _notify();
    }
  }

  void _onEvent(Map<String, dynamic> payload) {
    // Multiple callbacks can arrive after an account switch or screen closure.
    if (!_active) return;
    final event = ChatEvent.parse(payload);
    if ([
      ChatEventType.message,
      ChatEventType.read,
      ChatEventType.revoked,
    ].contains(event.type)) {
      ChatChanges.inboxChanged(userId);
    }
    if (event.conversationId != conversationId) return;
    final data = event.data;
    switch (event.type) {
      case ChatEventType.message:
        final ChatMessage m;
        try {
          m = ChatMessage.fromJson(data);
        } catch (_) {
          _errorMessage = 'Dữ liệu tin nhắn không hợp lệ. Hãy tải lại lịch sử.';
          _notify();
          return;
        }
        if (m.messageId.isEmpty || m.senderId.isEmpty) return;
        _mergeMessage(m);
        if (!m.isMine(userId)) _read(m.messageId);
      case ChatEventType.typing:
        if ((data['user_id'] ?? data['sender_id'])?.toString() == userId) {
          return;
        }
        _isPartnerTyping = data['typing'] == true || data['is_typing'] == true;
        _typingTimer?.cancel();
        if (_isPartnerTyping) {
          _typingTimer = Timer(const Duration(seconds: 4), () {
            _isPartnerTyping = false;
            _notify();
          });
        }
      case ChatEventType.read:
        final reader =
            (data['user_id'] ??
                    data['reader_id'] ??
                    data['reader_user_id'] ??
                    (data['reader'] is Map ? data['reader']['user_id'] : null))
                ?.toString();
        if (reader == null || reader == userId) return;
        final lastRead = BigInt.tryParse(data['message_id']?.toString() ?? '');
        if (lastRead == null || lastRead <= BigInt.zero) return;
        _rememberPartnerRead(lastRead.toString());
        _messages = _messages.map((m) {
          final id = BigInt.tryParse(m.messageId);
          return m.isMine(userId) && id != null && id <= lastRead
              ? m.copyWith(isRead: true)
              : m;
        }).toList();
      case ChatEventType.revoked:
        final id = data['message_id']?.toString();
        if (id != null) {
          for (final m in _messages.where((m) => m.messageId == id)) {
            _recall(m);
          }
          _recordRemoved(id);
          _pendingDeletes.remove(id);
        }
        _messages = _messages.where((m) => m.messageId != id).toList();
      case ChatEventType.accessChanged:
        unawaited(fetchFirstPage());
      case ChatEventType.unknown:
        return;
    }
    _boundMessages();
    _notify();
    unawaited(_persist());
  }

  void pause() {
    if (!_active) return;
    _readVisible = false;
    _socketRetry?.cancel();
    _sentHistoryTimer?.cancel();
    _sentHistoryTimer = null;
    _sentHistoryQueued = false;
    _isPartnerTyping = false;
    if (repository.stomp?.isConnected == true) {
      try {
        repository.sendTypingStatus(
          conversationId: conversationId,
          isTyping: false,
        );
      } catch (_) {}
    }
    _sentRead = null;
    repository.stomp?.disconnect();
  }

  void _rememberPartnerRead(String id) {
    final value = BigInt.tryParse(id);
    if (value != null &&
        value > BigInt.zero &&
        (_partnerReadThrough == null || value > _partnerReadThrough!)) {
      _partnerReadThrough = value;
    }
  }

  void _mergeMessage(ChatMessage message) {
    final quote = message.reply;
    if (quote != null && _removed.contains(quote.id.toString())) {
      message = message.copyWith(reply: ChatReply(quote.id, unavailable: true));
    }
    if (message.revoked && message.messageId.isNotEmpty) {
      if (!message.hidden && !_removed.contains(message.messageId)) {
        _recall(message);
      }
      _recordRemoved(message.messageId);
      _pendingDeletes.remove(message.messageId);
      _messages.removeWhere((m) => m.messageId == message.messageId);
      return;
    }
    if (_removed.contains(message.messageId)) return;
    // Never merge confirmed messages by text/time; identical messages are valid.
    final matches = _messages
        .where(
          (m) =>
              m.messageId.isNotEmpty && m.messageId == message.messageId ||
              m.messageId.isEmpty &&
                  message.clientMsgId.isNotEmpty &&
                  m.clientMsgId == message.clientMsgId,
        )
        .toList();
    for (final old in matches) {
      _acks.remove(old.clientMsgId)?.cancel();
    }
    _messages.removeWhere(matches.contains);
    if (message.isMine(userId) && message.isRead) {
      _rememberPartnerRead(message.messageId);
    }
    final id = BigInt.tryParse(message.messageId);
    final seen =
        message.isRead ||
        message.isMine(userId) &&
            id != null &&
            _partnerReadThrough != null &&
            id <= _partnerReadThrough!;
    _messages.insert(
      0,
      message.copyWith(status: MessageStatus.sent, isRead: seen),
    );
  }

  void _read(String id) {
    final value = BigInt.tryParse(id);
    if (value == null || value <= BigInt.zero) return;
    if (_pendingRead == null || value > _pendingRead!) _pendingRead = value;
    _flushRead();
  }

  void _flushRead() {
    if (!_active || !_readVisible || repository.stomp?.isConnected != true) {
      return;
    }
    final id = _pendingRead;
    if (id == null || (_sentRead != null && id <= _sentRead!)) return;
    try {
      repository.sendReadStatus(
        conversationId: conversationId,
        messageId: id.toString(),
      );
      _sentRead = id;
    } catch (_) {}
  }

  // The private queue need not echo a SEND back to this device. Read the
  // authoritative history after handing off, without resending the mutation
  // or correlating local attempts by their content/time.
  void _scheduleSentHistory() {
    if (!_active || !_readVisible || _accessDenied) return;
    _sentHistoryQueued = true;
    _sentHistoryTimer?.cancel();
    _sentHistoryTimer = Timer(sendRefreshDelay, () {
      _sentHistoryTimer = null;
      if (!_active || !_readVisible || _accessDenied) {
        _sentHistoryQueued = false;
        return;
      }
      if (_isLoading) return; // The running GET drains this request in finally.
      _sentHistoryQueued = false;
      unawaited(fetchFirstPage(showLoading: false));
    });
  }

  Future<void> fetchFirstPage({bool showLoading = true}) async {
    if (!_active || _isLoading) return;
    final generation = ++_generation;
    final deleteEpoch = _deleteEpoch;
    _isLoading = true;
    _isLoadingEarlier = false;
    _notify();
    try {
      final response = await repository.fetchMessages(
        conversationId,
        limit: 20,
      );
      if (!_active || generation != _generation) return;
      final pending = _outbox;
      if (response.conversationType != 'DIRECT') {
        _accessDenied = true;
        _hasNext = false;
        _messages = [];
        _errorMessage = 'Ứng dụng hiện chỉ hỗ trợ trò chuyện một-một.';
        repository.stomp?.disconnect();
        try {
          await repository.clearCachedMessages(userId, conversationId);
        } catch (_) {}
        return;
      }
      _messages = [...pending];
      for (final m in response.messages.reversed) {
        _mergeMessage(m);
      }
      _boundMessages();
      _observeDeletionState(response, deleteEpoch, first: true);
      _after = response.after;
      _hasNext = response.hasNext;
      _errorMessage = null;
      _accessDenied = false;
      // History marks the local reader on REST, but the peer also needs the
      // documented STOMP read receipt once our subscription is connected.
      final incomingIds = response.messages
          .where((m) => !m.isMine(userId) && !m.revoked)
          .map((m) => BigInt.tryParse(m.messageId))
          .whereType<BigInt>();
      BigInt? newestIncoming;
      for (final id in incomingIds) {
        if (newestIncoming == null || id > newestIncoming) newestIncoming = id;
      }
      if (newestIncoming != null) _read(newestIncoming.toString());
      ChatChanges.inboxChanged(userId);
      await _persist();
    } on AppFailure catch (e) {
      if (!_active || generation != _generation) return;
      _errorMessage = e.message;
      if (const [
        FailureKind.unauthorized,
        FailureKind.forbidden,
        FailureKind.notFound,
      ].contains(e.kind)) {
        _messages = _outbox;
        _hasNext = false;
        _accessDenied =
            e.kind == FailureKind.forbidden ||
            e.kind == FailureKind.notFound ||
            e.kind == FailureKind.unauthorized;
        if (_accessDenied) {
          _replyTarget = null;
          repository.stomp?.disconnect();
          try {
            await repository.clearCachedMessages(userId, conversationId);
          } catch (_) {}
        }
      }
    } catch (_) {
      if (_active) _errorMessage = 'Không thể tải tin nhắn. Hãy thử lại.';
    } finally {
      if (_active && generation == _generation) {
        _isLoading = false;
        _notify();
        if (_sentHistoryQueued && _sentHistoryTimer == null) {
          _scheduleSentHistory();
        }
      }
    }
  }

  Future<void> loadEarlierMessages() async {
    if (!_active ||
        _isLoading ||
        _isLoadingEarlier ||
        !_hasNext ||
        _after == null ||
        _messages.length >= 200) {
      return;
    }
    final generation = _generation, cursor = _after;
    final deleteEpoch = _deleteEpoch;
    _isLoadingEarlier = true;
    _notify();
    try {
      final page = await repository.fetchMessages(
        conversationId,
        after: cursor,
        limit: 20,
      );
      if (!_active || generation != _generation) return;
      for (final message in page.messages) {
        _mergeMessage(message);
      }
      _observeDeletionState(page, deleteEpoch);
      _boundMessages();
      _hasNext = page.hasNext && page.after != cursor && _messages.length < 200;
      _after = page.after;
      await _persist();
    } on AppFailure catch (e) {
      if (!_active || generation != _generation) return;
      _errorMessage = e.message;
      if (const [
        FailureKind.unauthorized,
        FailureKind.forbidden,
        FailureKind.notFound,
      ].contains(e.kind)) {
        _messages = _outbox;
        _hasNext = false;
        _accessDenied = true;
        repository.stomp?.disconnect();
        try {
          await repository.clearCachedMessages(userId, conversationId);
        } catch (_) {}
      }
    } catch (_) {
      if (_active) _errorMessage = 'Không thể tải tin nhắn cũ.';
    } finally {
      if (_active && generation == _generation) {
        _isLoadingEarlier = false;
        _notify();
      }
    }
  }

  void onTextChanged(String text) {
    if (!_active || !_ready || text == _draftText) return;
    _draftText = text;
    unawaited(_saveDraft());
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(milliseconds: 300), () {
      if (canCompose && repository.stomp?.isConnected == true) {
        try {
          repository.sendTypingStatus(
            conversationId: conversationId,
            isTyping: text.trim().isNotEmpty,
          );
        } catch (_) {}
      }
    });
  }

  Future<void> _saveDraft() {
    final snapshot = {
      'text': _draftText,
      'outbox': _outbox.map((m) => m.toJson()).toList(),
      'pending_deletes': _pendingDeletes.map(
        (id, scope) => MapEntry(id, scope.wire),
      ),
    };
    final write = _draftWrites.then((_) async {
      if (!_isCurrent()) return;
      if ((snapshot['text'] as String).isEmpty &&
          (snapshot['outbox'] as List).isEmpty &&
          (snapshot['pending_deletes'] as Map).isEmpty) {
        await draftStore.remove(userId: userId, name: _draftKey);
      } else {
        await draftStore.save(userId: userId, name: _draftKey, data: snapshot);
      }
      _draftDurable = true;
    });
    _draftWrites = write.catchError((Object _) {
      _draftDurable = false;
      if (_active) {
        _errorMessage = 'Không lưu được bản nháp. Hãy giữ màn hình này mở.';
        _notify();
      }
    });
    return _draftWrites;
  }

  Future<bool> _persist() async {
    if (!_active) return false;
    await _saveDraft();
    if (!_active || !_draftDurable) return false;
    try {
      await repository.saveCachedMessages(
        userId: userId,
        conversationId: conversationId,
        messages: _messages,
      );
    } catch (_) {
      if (_active) {
        _errorMessage = 'Không lưu được hội thoại trên máy.';
        _notify();
      }
    }
    return _active && _draftDurable;
  }

  String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
  ChatMessage? _replyTarget;
  ChatMessage? get replyTarget => _replyTarget;
  void selectReply(ChatMessage? target) {
    if (target != null &&
        (!canCompose ||
            target.revoked ||
            target.hidden ||
            target.conversationId != conversationId ||
            (int.tryParse(target.messageId) ?? 0) <= 0 ||
            _removed.contains(target.messageId) ||
            !_messages.any((m) => m.messageId == target.messageId))) {
      return;
    }
    _replyTarget = target;
    _notify();
  }

  ChatReply? _takeReply() {
    final target = _replyTarget;
    _replyTarget = null;
    return target == null ? null : ChatReply(int.parse(target.messageId));
  }

  bool _canSend() {
    if (!canCompose) return false;
    if (_sending.length >= 10) {
      _errorMessage = 'Đang gửi nhiều tin cùng lúc. Vui lòng chờ rồi thử lại.';
      _notify();
      return false;
    }
    return true;
  }

  Future<bool> sendTextMessage(String text) async {
    if (text.trim().isEmpty || !_canSend()) return false;
    final message = ChatMessage(
      messageId: '',
      clientMsgId: _id(),
      conversationId: conversationId,
      senderId: userId,
      senderName: currentUserName,
      reply: _takeReply(),
      content: ChatEmoteConverter.convertEmotes(text.trim()),
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );
    _messages.insert(0, message);
    _boundMessages();
    _draftText = '';
    _notify();
    if (!await _persist()) {
      _draftText = text;
      _setStatus(message.clientMsgId, MessageStatus.failed);
      return false;
    }
    await _sendExisting(message);
    return true;
  }

  Future<void> sendImageMessage(String path) async {
    if (!_canSend()) return;
    if (path.endsWith('.gif')) return;
    await _addImage(path, '[Hình ảnh]');
  }

  Future<void> sendGiphy(
    String url,
    Stream<List<int>> chunks, {
    required bool Function() stillCurrent,
  }) async {
    if (!stillCurrent() || !_canSend() || !isGiphyUrl(url)) return;
    // Validate the downloaded preview, but STOMP expects the GIPHY URL.
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in chunks) {
      if (!stillCurrent()) return;
      if (bytes.length + chunk.length > 4 * 1024 * 1024) {
        throw const AppFailure(FailureKind.rejected, 'GIF vượt quá 4 MB.');
      }
      bytes.add(chunk);
    }
    if (await ChatAttachmentStore.validateBytes(bytes.takeBytes()) != 'gif') {
      throw const AppFailure(
        FailureKind.rejected,
        'Tệp đã chọn không phải GIF.',
      );
    }
    if (stillCurrent() && _canSend()) await _addImage(url, '[GIF]');
  }

  Future<void> _addImage(String path, String text) async {
    final m = ChatMessage(
      messageId: '',
      clientMsgId: _id(),
      conversationId: conversationId,
      senderId: userId,
      senderName: currentUserName,
      reply: _takeReply(),
      content: text,
      messageType: text == '[GIF]' ? MessageType.gif : MessageType.image,
      mediaUrls: [path],
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );
    _messages.insert(0, m);
    _boundMessages();
    _notify();
    if (!await _persist()) {
      _setStatus(m.clientMsgId, MessageStatus.failed);
      return;
    }
    await _sendExisting(m);
  }

  Future<void> _sendExisting(ChatMessage original) async {
    if (!_active || !_sending.add(original.clientMsgId)) return;
    var message = original;
    var handedOff = false, uploadStarted = false;
    _setStatus(message.clientMsgId, MessageStatus.sending);
    try {
      await repository.stomp?.connect();
      if (!_active) return;
      if (!canCompose) throw StateError("Cannot send");
      if (repository.stomp?.isConnected != true) throw AppFailure.offline;
      if (message.messageType != MessageType.text &&
          message.mediaUrls.isNotEmpty &&
          !message.mediaUrls.first.startsWith('https://')) {
        final uploaded = await repository.uploadChatImage(
          message.mediaUrls.first,
          cancelToken: _uploadCancel,
          onProgress: (sent, total) {
            if (sent > 0) uploadStarted = true;
          },
        );
        if (!_active) return;
        message = message.copyWith(mediaUrls: [uploaded.url]);
        _replace(message);
        await _persist();
      }
      if (!_active) return;
      if (!canCompose) throw StateError("Cannot send");
      // Persist uncertainty BEFORE a non-replayable write reaches the socket.
      _setStatus(message.clientMsgId, MessageStatus.unconfirmed);
      if (!await _persist()) {
        _setStatus(message.clientMsgId, MessageStatus.failed);
        return;
      }
      if (!_active) return;
      if (!canCompose) throw StateError("Cannot send");
      handedOff = true;
      repository.sendStompMessage(
        conversationId: conversationId,
        content: message.content,
        clientMsgId: message.clientMsgId,
        mediaUrls: message.mediaUrls,
        replyToMessageId: message.reply?.id,
      );
      _scheduleSentHistory();
      // A synchronous test/broadcast may already have confirmed this message.
      if (_outbox.any((m) => m.clientMsgId == message.clientMsgId)) {
        _setStatus(message.clientMsgId, MessageStatus.sending);
        _acks.remove(message.clientMsgId)?.cancel();
        _acks[message.clientMsgId] = Timer(ackTimeout, () {
          _acks.remove(message.clientMsgId);
          if (!_active) return;
          _setStatus(message.clientMsgId, MessageStatus.unconfirmed);
          _boundMessages();
          // One bounded follow-up read also covers a delayed server commit.
          _scheduleSentHistory();
          unawaited(_persist());
        });
      }
    } catch (_) {
      _setStatus(
        message.clientMsgId,
        handedOff || uploadStarted
            ? MessageStatus.unconfirmed
            : MessageStatus.failed,
      );
      if (_active) {
        _errorMessage = handedOff || uploadStarted ? null : 'Chưa gửi được';
      }
    } finally {
      _sending.remove(message.clientMsgId);
      _boundMessages();
      if (_active) {
        await _persist();
        _notify();
      }
    }
  }

  Future<void> retryFailedMessage(ChatMessage message) async {
    if (!canCompose) return;
    if (message.status == MessageStatus.unconfirmed) {
      await reconnect();
      return;
    }
    if (message.status != MessageStatus.failed) return;
    await _sendExisting(message); // Same local ID and uploaded URL, one bubble.
  }

  void _recordRemoved(String id) {
    _removed.add(id);
    if (_replyTarget?.messageId == id) _replyTarget = null;
    for (var i = 0; i < _messages.length; i++) {
      final quote = _messages[i].reply;
      if (quote != null && quote.id.toString() == id) {
        _messages[i] = _messages[i].copyWith(
          reply: ChatReply(quote.id, unavailable: true),
        );
      }
    }
    final recalled = _revocations[id];
    final previous = visibleMessages
        .where((m) => m.messageId.isNotEmpty && m.messageId != id && !m.hidden)
        .firstOrNull;
    final preview = recalled ?? previous;
    ChatChanges.removed(
      userId,
      id,
      preview == null
          ? ''
          : preview.revoked
          ? (preview.isMine(userId)
                ? 'Bạn đã xóa một tin nhắn'
                : 'Tin nhắn đã được thu hồi.')
          : preview.content.isNotEmpty
          ? preview.content
          : preview.messageType == MessageType.gif
          ? '[GIF]'
          : '[Hình ảnh]',
      preview?.revoked == true && preview?.isMine(userId) == true,
      preview?.messageId,
    );
    while (_removed.length > 200) {
      _removed.remove(_removed.first);
    }
  }

  void _observeDeletionState(
    ChatMessagesResponse page,
    int epoch, {
    bool first = false,
  }) {
    // A GET started before/during DELETE cannot verify that mutation.
    if (epoch != _deleteEpoch || isDeleting) {
      _historyEpoch = null;
      return;
    }
    if (first) {
      _historyEpoch = epoch;
      _freshHistoryIds.clear();
    }
    final visible = page.messages
        .where((m) => !m.revoked)
        .map((m) => m.messageId)
        .toSet();
    if (_historyEpoch == epoch) _freshHistoryIds.addAll(visible);
    for (final id in _pendingDeletes.keys.toList()) {
      if (visible.contains(id)) {
        _pendingDeletes.remove(id);
      } else if (!page.hasNext &&
          _historyEpoch == epoch &&
          !_freshHistoryIds.contains(id)) {
        _recordRemoved(id);
        _pendingDeletes.remove(id);
        _messages.removeWhere((m) => m.messageId == id);
      }
    }
  }

  Future<bool> deleteMessage(
    ChatMessage message,
    MessageDeleteScope scope,
  ) async {
    if (!_active || _accessDenied || isDeleting) return false;
    final id = message.messageId;
    final known = _messages
        .where((m) => m.messageId == id && id.isNotEmpty)
        .firstOrNull;
    if (known == null ||
        (int.tryParse(id) ?? 0) <= 0 ||
        (scope == MessageDeleteScope.everyone && !known.isMine(userId))) {
      _errorMessage = 'Bạn không có quyền thực hiện thao tác này với tin nhắn.';
      _notify();
      return false;
    }
    if (_pendingDeletes.containsKey(id)) {
      _errorMessage =
          'Chưa xác nhận kết quả trước đó. Hãy tải lại lịch sử để kiểm tra.';
      _notify();
      return false;
    }
    if (_pendingDeletes.length >= 10) {
      _errorMessage = 'Hãy tải lại lịch sử trước khi tiếp tục xóa tin nhắn.';
      _notify();
      return false;
    }
    _deleting.add(id);
    ++_deleteEpoch;
    _historyEpoch = null;
    _pendingDeletes[id] = scope;
    _errorMessage = null;
    _notify();
    try {
      if (!await _persist()) {
        _pendingDeletes.remove(id);
        return false;
      }
      if (!_active) return false;
      await repository.deleteMessage(id, scope);
      if (!_active) return false;
      _pendingDeletes.remove(id);
      if (scope == MessageDeleteScope.everyone) {
        _recall(message);
      } else {
        _revocations.remove(id);
      }
      _recordRemoved(id);
      _messages.removeWhere((m) => m.messageId == id);
      return true;
    } on AppFailure catch (error) {
      if (!_active) return false;
      final definitive = const [
        FailureKind.rejected,
        FailureKind.forbidden,
        FailureKind.notFound,
        FailureKind.unauthorized,
      ].contains(error.kind);
      if (definitive) _pendingDeletes.remove(id);
      _errorMessage = definitive ? error.message : 'Chưa xác nhận được kết quả xóa tin nhắn. Hãy tải lại lịch sử để kiểm tra.';
      return false;
    } catch (_) {
      if (_active) {
        _errorMessage = 'Chưa xác nhận được kết quả xóa tin nhắn. Hãy tải lại lịch sử để kiểm tra.';
      }
      return false;
    } finally {
      _deleting.remove(id);
      ++_deleteEpoch;
      if (_active) {
        await _persist();
        _notify();
      }
    }
  }

  void _replace(ChatMessage message) {
    if (!_active) return;
    final index = _messages.indexWhere(
      (m) => m.clientMsgId == message.clientMsgId,
    );
    if (index >= 0) _messages[index] = message;
  }

  void _setStatus(String id, MessageStatus status) {
    if (!_active) return;
    final index = _messages.indexWhere(
      (m) => m.clientMsgId == id && m.messageId.isEmpty,
    );
    if (index >= 0) {
      _messages[index] = _messages[index].copyWith(status: status);
      _notify();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ++_generation;
    _socketRetry?.cancel();
    _uploadCancel.cancel();
    _typingTimer?.cancel();
    _typingDebounce?.cancel();
    _sentHistoryTimer?.cancel();
    for (final timer in _acks.values) {
      timer.cancel();
    }
    unawaited(_socketStates?.cancel());
    repository.stomp?.unsubscribe('/user/queue/messages');
    repository.stomp?.disconnect();
    super.dispose();
  }
}
