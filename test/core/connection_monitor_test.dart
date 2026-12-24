import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';

class _ConnectivityProbe implements Connectivity {
  final changes = StreamController<List<ConnectivityResult>>(sync: true);
  final checks = <Completer<List<ConnectivityResult>>>[];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() {
    final check = Completer<List<ConnectivityResult>>();
    checks.add(check);
    return check.future;
  }
}

void main() {
  test('A late connectivity check cannot undo a newer network event', () async {
    final probe = _ConnectivityProbe();
    final monitor = DeviceConnectionMonitor(connectivity: probe);
    addTearDown(probe.changes.close);
    addTearDown(monitor.dispose);

    final start = monitor.start();
    probe.changes.add([ConnectivityResult.wifi]);
    probe.checks.single.complete([ConnectivityResult.none]);
    await start;
    expect(monitor.status, ConnectionStatus.available);

    final earlier = monitor.check();
    final later = monitor.check();
    probe.checks.last.complete([ConnectivityResult.none]);
    await later;
    probe.checks[1].complete([ConnectivityResult.mobile]);
    await earlier;
    expect(monitor.status, ConnectionStatus.offline);
  });
}
