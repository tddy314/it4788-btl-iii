import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../app/app_dependencies.dart';
import '../../../core/network/connection_monitor.dart';
import '../data/notification_repository.dart';
import 'notification_controller.dart';

/// One notification list/count per signed-in account, available before tab visits.
/// The shell receives only a listenable boolean, with no feature dependency.
class NotificationSession extends ChangeNotifier
    with WidgetsBindingObserver
    implements ValueListenable<bool> {
  NotificationSession(this.dependencies) {
    dependencies.session.addListener(_sessionChanged);
    dependencies.connection.addListener(_connectionChanged);
    WidgetsBinding.instance.addObserver(this);
    _connection = dependencies.connection.status;
    _sessionChanged();
  }

  final AppDependencies dependencies;
  NotificationController? _controller;
  String? _userId;
  late ConnectionStatus _connection;
  bool _disposed = false, _initializing = false, _foreground = true;
  bool _refreshPending = false;
  int _generation = 0;

  NotificationController? get controller => _controller;
  @override
  bool get value =>
      !_disposed &&
      dependencies.session.tokens?.userId == _userId &&
      (_controller?.unreadCount ?? 0) > 0;

  Timer? _timer;
  void _schedulePolling() {
    _timer?.cancel();
    if (_disposed ||
        !_foreground ||
        _controller == null ||
        _connection == ConnectionStatus.offline) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_initializing) unawaited(_controller!.pollUnread());
    });
  }

  void _sessionChanged() {
    final userId = dependencies.session.tokens?.userId;
    if (_disposed || userId == _userId) return;
    final generation = ++_generation;
    _refreshPending = false;
    _controller?.removeListener(_changed);
    _controller?.dispose();
    _controller = null;
    _userId = userId;
    _initializing = userId != null;
    if (userId != null) {
      final controller = NotificationController(
        repository: NotificationRepository(
          api: dependencies.api,
          cache: dependencies.cache,
          privateStore: dependencies.drafts,
        ),
        userId: userId,
        isCurrent: () =>
            !_disposed &&
            generation == _generation &&
            dependencies.session.tokens?.userId == userId,
      );
      _controller = controller;
      controller.addListener(_changed);
      unawaited(
        controller.initialize().whenComplete(() {
          if (!_disposed && generation == _generation) {
            _initializing = false;
            if (_refreshPending) {
              _refreshPending = false;
              unawaited(refresh());
            }
          }
        }),
      );
    }
    _schedulePolling();
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() async {
    if (_disposed || !_foreground) return;
    if (_initializing) {
      _refreshPending = true;
      return;
    }
    await _controller?.refresh();
  }

  void _connectionChanged() {
    final previous = _connection;
    _connection = dependencies.connection.status;
    _schedulePolling();
    if (previous == ConnectionStatus.offline &&
        _connection == ConnectionStatus.available) {
      unawaited(refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _schedulePolling();
    if (_foreground) unawaited(refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    ++_generation;
    dependencies.session.removeListener(_sessionChanged);
    dependencies.connection.removeListener(_connectionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_changed);
    _controller?.dispose();
    super.dispose();
  }
}

class NotificationSessionScope extends InheritedNotifier<NotificationSession> {
  const NotificationSessionScope({
    super.key,
    required NotificationSession session,
    required super.child,
  }) : super(notifier: session);

  static NotificationSession? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<NotificationSessionScope>()
      ?.notifier;
}
