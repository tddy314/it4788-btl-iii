import 'package:flutter/widgets.dart';

import '../core/network/connection_monitor.dart';
import 'app_scope.dart';

mixin Reconnect<T extends StatefulWidget> on State<T> {
  ConnectionMonitor? _network;
  bool _offline = false;
  void onReconnect();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = AppScope.of(context).connection;
    if (next == _network) return;
    _network?.removeListener(_changedNetwork);
    _network = next;
    _offline = next.status == ConnectionStatus.offline;
    next.addListener(_changedNetwork);
  }

  void _changedNetwork() {
    final status = _network?.status;
    if (status == ConnectionStatus.offline) _offline = true;
    if (_offline && status == ConnectionStatus.available) {
      _offline = false;
      if (mounted) onReconnect();
    }
  }

  @override
  void dispose() {
    _network?.removeListener(_changedNetwork);
    super.dispose();
  }
}
