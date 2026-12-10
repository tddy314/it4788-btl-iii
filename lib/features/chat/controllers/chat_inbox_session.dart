import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../app/app_dependencies.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/network/connection_monitor.dart';
import '../data/chat_changes.dart';
import '../data/chat_repository.dart';
import '../data/shared_stomp.dart';
import '../data/stomp_client.dart';
import '../models/chat_event.dart';

/// The unread indicator and chat screens share one account-scoped socket.
class ChatInboxSession extends ChangeNotifier
    with WidgetsBindingObserver
    implements ValueListenable<bool> {
  ChatInboxSession(this.dependencies, {this.transportFactory}) {
    _connection = dependencies.connection.status;
    dependencies.session.addListener(_sessionChanged);
    dependencies.connection.addListener(_connectionChanged);
    WidgetsBinding.instance.addObserver(this);
    _changes = ChatChanges.inbox.listen((userId) {
      if (userId == _userId) _scheduleRefresh();
    });
    _sessionChanged();
  }
  final AppDependencies dependencies;
  final SqbStompClient Function()? transportFactory;
  static const _cacheName = 'chat.inbox-unread.v1';
  SharedStomp? _socket;
  ChatRepository? _repository;
  StreamSubscription<String>? _changes;
  Timer? _refreshTimer;
  Future<void>? _refreshWork;
  Future<void> _writes = Future.value();
  String? _userId;
  int _epoch = 0;
  bool _disposed = false,
      _unread = false,
      _restoring = false,
      _foreground = true;
  late ConnectionStatus _connection;

  bool _current(int epoch) =>
      !_disposed &&
      epoch == _epoch &&
      dependencies.session.tokens?.userId == _userId;
  @override
  bool get value =>
      !_disposed &&
      _userId != null &&
      dependencies.session.tokens?.userId == _userId &&
      _unread;
  SqbStompClient? socketLease() => _current(_epoch) ? _socket?.lease() : null;

  Future<String?> readMarker(String conversationId) async {
    final epoch = _epoch, userId = _userId;
    if (userId == null || !_current(epoch)) return null;
    await _writes;
    if (!_current(epoch)) return null;
    final data = await dependencies.drafts.read(
      userId: userId,
      name: 'chat.read-marker.v1/$conversationId',
    );
    if (!_current(epoch)) return null;
    return data?['message_id']?.toString();
  }

  void _rememberRead(ChatEvent event, int epoch, String userId) {
    final data = event.data;
    final reader =
        (data['user_id'] ??
                data['reader_id'] ??
                data['reader_user_id'] ??
                (data['reader'] is Map ? data['reader']['user_id'] : null))
            ?.toString();
    final id = BigInt.tryParse(data['message_id']?.toString() ?? '');
    final conversation = BigInt.tryParse(event.conversationId);
    if (reader == null ||
        reader == userId ||
        id == null ||
        id <= BigInt.zero ||
        conversation == null ||
        conversation <= BigInt.zero) {
      return;
    }
    _writes = _writes
        .then((_) async {
          if (!_current(epoch)) return;
          final name = 'chat.read-marker.v1/${event.conversationId}';
          final old = await dependencies.drafts.read(
            userId: userId,
            name: name,
          );
          if (!_current(epoch)) return;
          final previous = BigInt.tryParse(
            old?['message_id']?.toString() ?? '',
          );
          if (previous != null && previous >= id) return;
          await dependencies.drafts.save(
            userId: userId,
            name: name,
            data: {'message_id': id.toString()},
          );
        })
        .catchError((Object _) {});
  }

  void _sessionChanged() {
    final userId = dependencies.session.tokens?.userId;
    if (_disposed || userId == _userId) return;
    final epoch = ++_epoch;
    _refreshTimer?.cancel();
    _repository?.dispose();
    _socket?.dispose();
    _socket = null;
    _repository = null;
    _refreshWork = null;
    _userId = userId;
    _unread = false;
    _restoring = userId != null;
    if (userId != null) {
      _socket = SharedStomp(
        transportFactory?.call() ??
            SqbStompClient(
              url: Uri.parse(dependencies.config.normalizedBaseUrl)
                  .resolve('ws')
                  .replace(scheme: 'wss')
                  .toString(),
              tokenProvider: () async {
                if (!_current(epoch)) return null;
                if (dependencies.connection.status ==
                    ConnectionStatus.offline) {
                  throw AppFailure.offline;
                }
                return dependencies.session.tokens?.accessToken;
              },
            ),
      )..setEnabled(_foreground);
      final repo = ChatRepository(
        api: dependencies.api,
        cache: dependencies.cache,
        mediaUploadService: dependencies.mediaUpload,
        privateStore: dependencies.drafts,
        stompClient: _socket!.lease(),
      );
      _repository = repo;
      repo.stomp!.subscribe('/user/queue/messages', (payload) {
        if (!_current(epoch)) return;
        final event = ChatEvent.parse(payload);
        if (event.type == ChatEventType.read) {
          _rememberRead(event, epoch, userId);
        }
        if (event.type != ChatEventType.typing &&
            event.type != ChatEventType.unknown) {
          _scheduleRefresh();
        }
      });
      unawaited(_restore(epoch, userId));
    }
    notifyListeners();
  }

  Future<void> _restore(int epoch, String userId) async {
    try {
      final cached = await dependencies.drafts.read(
        userId: userId,
        name: _cacheName,
      );
      if (!_current(epoch)) return;
      if (cached?['unread'] is bool) {
        _unread = cached!['unread'] as bool;
        notifyListeners();
      }
    } catch (_) {
      /* A broken cache cannot block a server read. */
    }
    if (!_current(epoch)) return;
    _restoring = false;
    await refresh();
  }

  void _scheduleRefresh() {
    if (_disposed || !_foreground || _userId == null) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(refresh());
    });
  }

  Future<void> refresh() {
    if (_disposed || !_foreground || _restoring || _repository == null) {
      return Future.value();
    }
    final epoch = _epoch;
    return _refreshWork ??= _refresh(epoch, _repository!).whenComplete(() {
      if (_current(epoch)) _refreshWork = null;
    });
  }

  Future<void> _refresh(int epoch, ChatRepository repo) async {
    try {
      String? cursor, after;
      final seen = <String>{};
      bool? unread;
      // No global unread total exists. Scan until a positive result or the end;
      // do not conclude zero from the first page or from a non-advancing cursor.
      for (var pageIndex = 0; pageIndex < 20; pageIndex++) {
        final page = await repo.fetchConversations(
          cursor: cursor,
          after: cursor == null ? after : null,
          limit: 50,
        );
        if (!_current(epoch)) return;
        if (page.items.any((c) => c.type == 'DIRECT' && c.unreadCount > 0)) {
          unread = true;
          break;
        }
        if (!page.hasNext) {
          unread = false;
          break;
        }
        cursor = page.nextCursor;
        after = page.after;
        final next = cursor == null ? 'after:$after' : 'cursor:$cursor';
        if ((cursor == null && after == null) || !seen.add(next)) {
          throw AppFailure.invalidData;
        }
      }
      if (unread == null) throw AppFailure.invalidData;
      if (!_current(epoch)) return;
      _unread = unread;
      notifyListeners();
      final userId = _userId!;
      final snapshot = {'unread': unread};
      _writes = _writes
          .then((_) async {
            if (_current(epoch)) {
              await dependencies.drafts.save(
                userId: userId,
                name: _cacheName,
                data: snapshot,
              );
            }
          })
          .catchError((Object _) {});
      if (_foreground) await repo.stomp?.connect();
    } on AppFailure catch (e) {
      if (_current(epoch) &&
          [
            FailureKind.unauthorized,
            FailureKind.forbidden,
            FailureKind.notFound,
          ].contains(e.kind)) {
        _unread = false;
        notifyListeners();
        repo.stomp?.disconnect();
        final userId = _userId!;
        try {
          await _writes;
          if (_current(epoch)) {
            await dependencies.drafts.remove(userId: userId, name: _cacheName);
          }
        } catch (_) {}
      }
    } catch (_) {
      /* Operational failure preserves the last known count. */
    }
  }

  void _connectionChanged() {
    final previous = _connection;
    _connection = dependencies.connection.status;
    if (_connection == ConnectionStatus.offline) {
      _socket?.transport.disconnect();
    }
    if (previous == ConnectionStatus.offline &&
        _connection == ConnectionStatus.available) {
      unawaited(refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _socket?.setEnabled(_foreground);
    if (_foreground) {
      unawaited(refresh());
    } else {
      _refreshTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_epoch;
    _refreshTimer?.cancel();
    unawaited(_changes?.cancel());
    dependencies.session.removeListener(_sessionChanged);
    dependencies.connection.removeListener(_connectionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _repository?.dispose();
    _socket?.dispose();
    super.dispose();
  }
}

class ChatInboxScope extends InheritedWidget {
  const ChatInboxScope({
    super.key,
    required this.session,
    required super.child,
  });
  final ChatInboxSession session;
  static ChatInboxSession? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChatInboxScope>()?.session;
  @override
  bool updateShouldNotify(ChatInboxScope oldWidget) =>
      oldWidget.session != session;
}
