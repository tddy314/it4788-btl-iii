import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/widgets/app_states.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  final _cancel = CancelToken();
  Future<List<_Device>>? _devices;
  bool _working = false;

  Future<List<_Device>> _fetch() => AppScope.of(context).api.get(
    'devices',
    cancelToken: _cancel,
    decode: (data) {
      if (data is! Map<String, dynamic> || data['devices'] is! List) {
        throw AppFailure.invalidData;
      }
      return (data['devices'] as List).map(_Device.fromJson).toList();
    },
  );

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  Future<void> _change(_Device device, {required bool remove}) async {
    if (_working ||
        device.current != false ||
        (!remove && device.active != true)) {
      return;
    }
    final dependencies = AppScope.of(context);
    final account = dependencies.session.tokens?.userId;
    if (account == null) return;
    final action = remove ? 'Xóa thiết bị' : 'Đăng xuất thiết bị';
    setState(() => _working = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action?'),
        content: Text(device.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (!mounted || dependencies.session.tokens?.userId != account) return;
    if (confirmed != true) {
      setState(() => _working = false);
      return;
    }

    AppFailure? failure;
    try {
      final latest = await _fetch();
      if (!mounted || dependencies.session.tokens?.userId != account) return;
      final matches = latest.where((entry) => entry.id == device.id);
      if (matches.length > 1) throw AppFailure.invalidData;
      final current = matches.firstOrNull;
      if (current != null) {
        if (current.current != false) {
          throw const AppFailure(
            FailureKind.forbidden,
            'Không thể thay đổi thiết bị này.',
          );
        }
        if (remove || current.active == true) {
          final path = 'devices/${Uri.encodeComponent(current.id)}';
          await dependencies.api.request<void>(
            remove ? path : '$path/logout',
            method: remove ? 'DELETE' : 'POST',
            cancelToken: _cancel,
            decode: (_) {},
          );
        } else if (current.active == null) {
          throw AppFailure.invalidData;
        }
      }
    } on AppFailure catch (error) {
      failure = error;
    } catch (_) {
      failure = AppFailure.invalidData;
    }
    if (!mounted || dependencies.session.tokens?.userId != account) return;

    // Always reconcile against the list before allowing another action.
    final refreshed = _fetch();
    setState(() {
      _devices = refreshed;
    });
    try {
      final devices = await refreshed;
      final matching = devices.where((entry) => entry.id == device.id);
      if (matching.isEmpty ||
          (!remove && matching.every((entry) => entry.active == false))) {
        failure = null;
      }
    } catch (_) {
      // The list displays its own reload error and disables device actions.
    }
    if (!mounted || dependencies.session.tokens?.userId != account) return;
    setState(() => _working = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failure?.message ?? 'Thành công')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Thiết bị đăng nhập'),
      actions: [
        IconButton(
          tooltip: 'Tải lại',
          onPressed: _working
              ? null
              : () => setState(() {
                  _devices = null;
                }),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<_Device>>(
        future: _devices ??= _fetch(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoadingState();
          }
          final devices = snapshot.data;
          if (devices == null) {
            final error = snapshot.error;
            return AppErrorState(
              message: error is AppFailure
                  ? error.message
                  : 'Chưa tải được thiết bị.',
              onRetry: _working
                  ? null
                  : () => setState(() {
                      _devices = null;
                    }),
            );
          }
          if (devices.isEmpty) {
            return const AppEmptyState(title: 'Chưa có thiết bị');
          }
          final dates = MaterialLocalizations.of(context);
          return ListView.separated(
            itemCount: devices.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final device = devices[index];
              return ListTile(
                leading: Icon(
                  device.mobile ? Icons.smartphone : Icons.devices_outlined,
                ),
                title: Text(device.name),
                subtitle: Text(
                  [
                    if (device.current == true) 'Thiết bị này',
                    if (device.current != true && device.active == true)
                      'Đang đăng nhập',
                    if (device.current != true && device.active == false)
                      'Đã đăng xuất',
                    if (device.lastActive case final DateTime date)
                      'Hoạt động gần nhất · ${dates.formatCompactDate(date.toLocal())}',
                  ].join('\n'),
                ),
                trailing: device.current != false
                    ? null
                    : PopupMenuButton<bool>(
                        enabled: !_working,
                        tooltip: 'Thao tác thiết bị',
                        onSelected: (remove) => _change(device, remove: remove),
                        itemBuilder: (_) => [
                          if (device.active == true)
                            const PopupMenuItem(
                              value: false,
                              child: Text('Đăng xuất thiết bị'),
                            ),
                          const PopupMenuItem(
                            value: true,
                            child: Text('Xóa thiết bị'),
                          ),
                        ],
                      ),
              );
            },
          );
        },
      ),
    ),
  );
}

class _Device {
  const _Device(
    this.id,
    this.name,
    this.mobile,
    this.active,
    this.current,
    this.lastActive,
  );

  final String id;
  final String name;
  final bool mobile;
  final bool? active;
  final bool? current;
  final DateTime? lastActive;

  factory _Device.fromJson(Object? data) {
    if (data is! Map<String, dynamic>) throw AppFailure.invalidData;
    final id = data['device_id'];
    if (id is! String || id.trim().isEmpty || id == '.' || id == '..') {
      throw AppFailure.invalidData;
    }
    final platform = data['platform'];
    final name = data['device_name'] as String?;
    return _Device(
      id,
      [
        if (name != null && name.trim().isNotEmpty && name.trim() != 'Thiết bị')
          name.trim(),
        switch (platform) {
          'ANDROID' => 'Android',
          'IOS' => 'iOS',
          _ => platform?.toString() ?? 'Thiết bị',
        },
        if (data['os_version'] case final String version) version,
        '…${id.substring(id.length > 6 ? id.length - 6 : 0)}',
      ].join(' · '),
      platform == 'ANDROID' || platform == 'IOS',
      data['is_active'] as bool?,
      data['is_current_device'] as bool?,
      DateTime.tryParse(data['last_active_at']?.toString() ?? ''),
    );
  }
}
