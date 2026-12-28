import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/network/api_client.dart';
import '../../core/network/connection_monitor.dart';
import 'device_identity.dart';

/// Only trust a full devices response for the same native login.
class DeviceSessionCheck with WidgetsBindingObserver {
  DeviceSessionCheck(this.api, this.identity);
  final ApiClient api;
  final DeviceIdentity identity;
  Timer? _timer;
  bool _checking = false, _disposed = false;
  int? _verified;
  void start() {
    WidgetsBinding.instance.addObserver(this);
    api.session.addListener(_schedule);
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _schedule();
    } else {
      _timer?.cancel();
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (_disposed ||
        api.session.tokens?.nativeAuth != true ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(check()),
    );
    unawaited(check());
  }

  Future<void> check() async {
    final generation = api.session.generation;
    if (_disposed ||
        _checking ||
        api.session.tokens?.nativeAuth != true ||
        api.connection.status == ConnectionStatus.offline) {
      return;
    }
    _checking = true;
    try {
      final id = await identity.existingId();
      if (id == null ||
          id.isEmpty ||
          _disposed ||
          api.session.generation != generation) {
        return;
      }
      final state = await api.get(
        'devices',
        decode: (data) =>
            evaluate(data, id, previouslySeen: _verified == generation),
      );
      if (_disposed || api.session.generation != generation) return;
      if (state == true) {
        _verified = generation;
      }
      if (state == false) {
        await api.session.clear();
      }
    } catch (_) {
      // A failed request or missing metadata is not evidence of a revocation.
    } finally {
      _checking = false;
    }
  }

  static bool? evaluate(
    Object? data,
    String id, {
    required bool previouslySeen,
  }) {
    if (data is! Map || data['devices'] is! List || data['has_next'] == true) {
      return null;
    }
    final devices = data['devices'] as List;
    if (devices.any(
      (d) =>
          d is! Map ||
          d['device_id'] is! String ||
          d['device_id'].toString().isEmpty,
    )) {
      return null;
    }
    final matches = devices.where((d) => d['device_id'] == id);
    if (matches.isEmpty) return previouslySeen ? false : null;
    if (matches.length != 1) return null;
    final active = matches.single['is_active'];
    return active is bool ? active : null;
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    api.session.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
  }
}
