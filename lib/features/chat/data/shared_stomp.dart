import 'dart:async';

import 'stomp_client.dart';

/// One authenticated transport with independent subscriptions for each screen.
class SharedStomp {
  SharedStomp(this.transport);
  final SqbStompClient transport;
  final _leases = <_StompLease>{};
  final _destinations = <String>{};
  bool _disposed = false, _enabled = true;

  SqbStompClient lease() {
    final lease = _StompLease(this);
    if (_disposed) {
      lease.dispose();
    } else {
      _leases.add(lease);
    }
    return lease;
  }

  void setEnabled(bool enabled) {
    _enabled = enabled;
    if (!enabled) transport.disconnect();
  }

  Future<void> _connect() async {
    if (!_disposed && _enabled) await transport.connect();
  }

  void _sync() {
    if (_disposed) return;
    final wanted = <String>{
      for (final lease in _leases.where((l) => l._active))
        ...lease._callbacks.keys,
    };
    for (final destination in _destinations.difference(wanted)) {
      transport.unsubscribe(destination);
    }
    for (final destination in wanted.difference(_destinations)) {
      transport.subscribe(destination, (data) {
        for (final lease in _leases.toList()) {
          if (lease._active) lease._callbacks[destination]?.call(data);
        }
      });
    }
    _destinations
      ..clear()
      ..addAll(wanted);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final lease in _leases.toList()) {
      lease.dispose();
    }
    _leases.clear();
    transport.dispose();
  }
}

class _StompLease extends SqbStompClient {
  _StompLease(this.owner)
    : super(url: owner.transport.url, tokenProvider: () async => null) {
    _stateSubscription = owner.transport.stateStream.listen((state) {
      if (_active && !_states.isClosed) _states.add(state);
    });
  }
  final SharedStomp owner;
  final _callbacks = <String, StompMessageCallback>{};
  final _states = StreamController<StompConnectionState>.broadcast();
  StreamSubscription<StompConnectionState>? _stateSubscription;
  bool _active = true, _closed = false;
  @override
  bool get isConnected =>
      !_closed && _active && owner._enabled && owner.transport.isConnected;
  @override
  StompConnectionState get state => isConnected
      ? StompConnectionState.connected
      : StompConnectionState.disconnected;
  @override
  Stream<StompConnectionState> get stateStream => _states.stream;
  @override
  String? get lastError => owner.transport.lastError;
  @override
  Future<void> connect() async {
    if (_closed) return;
    _active = true;
    owner._sync();
    await owner._connect();
  }

  @override
  String subscribe(String destination, StompMessageCallback callback) {
    if (_closed) return destination;
    _callbacks[destination] = callback;
    owner._sync();
    return destination;
  }

  @override
  void unsubscribe(String destination) {
    _callbacks.remove(destination);
    owner._sync();
  }

  @override
  void send(String destination, Map<String, dynamic> body) {
    if (!isConnected) throw StateError('Chat disconnected');
    owner.transport.send(destination, body);
  }

  @override
  void disconnect() {
    if (_closed || !_active) return;
    _active = false;
    owner._sync();
    if (!_states.isClosed) _states.add(StompConnectionState.disconnected);
  }

  @override
  void dispose() {
    if (_closed) return;
    disconnect();
    _closed = true;
    owner._leases.remove(this);
    owner._sync();
    unawaited(_stateSubscription?.cancel());
    unawaited(_states.close());
    super.dispose();
  }
}
