import 'package:it4788_btl/core/widgets/sqb_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/widgets/app_states.dart';
import '../../app/app_scope.dart';
import 'presentation/background_settings.dart';

import '../auth/auth_controller.dart';
import 'presentation/devices_screen.dart';

abstract final class SettingsRoutes {
  static const settings = '/settings';
  static const changePassword = '/settings/change-password';
  static const pushSettings = '/settings/push';
}

/// Menu cài đặt tài khoản, không thay thế màn hồ sơ của thành viên 4.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.auth, this.embedded = false});
  final AuthController auth;
  final bool embedded;
  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text(
          'Bạn sẽ cần đăng nhập lại để truy cập nội dung. Nếu mất mạng, ứng dụng chỉ có thể đăng xuất trên máy này.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final body = ListenableBuilder(
      listenable: auth,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Cài đặt tài khoản',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListenableBuilder(
                  listenable: AppScope.of(context).appearance,
                  builder: (context, _) {
                    final appearance = AppScope.of(context).appearance;
                    return ListTile(
                      leading: const Icon(Icons.contrast_rounded),
                      title: const Text('Giao diện'),
                      subtitle: const Text('Lưu lựa chọn trên thiết bị này'),
                      trailing: SqbSelect<ThemeMode>(
                        value: appearance.mode,
                        compact: true,
                        items: const [
                          DropdownMenuItem(
                            value: ThemeMode.light,
                            child: Text('Sáng'),
                          ),
                          DropdownMenuItem(
                            value: ThemeMode.dark,
                            child: Text('Tối'),
                          ),
                        ],
                        onChanged: appearance.saving
                            ? null
                            : (value) async {
                                if (value == null) return;
                                final saved = await appearance.setMode(value);
                                if (!saved && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Chưa lưu được giao diện. Hãy thử lại.',
                                      ),
                                    ),
                                  );
                                }
                              },
                      ),
                    );
                  },
                ),

                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Đổi mật khẩu'),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: !auth.busy,
                  onTap: () =>
                      Navigator.of(context)
                          .pushNamed(SettingsRoutes.changePassword),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: const Text('Cài đặt thông báo'),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: !auth.busy,
                  onTap: () =>
                      Navigator.of(context)
                          .pushNamed(SettingsRoutes.pushSettings),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Đăng xuất'),
                  enabled: !auth.busy,
                  onTap: () => _logout(context),
                ),
                if (!kIsWeb &&
                    const [
                      TargetPlatform.android,
                      TargetPlatform.iOS,
                    ].contains(defaultTargetPlatform))
                  ListTile(
                    leading: const Icon(Icons.power_settings_new),
                    title: const Text('Đóng ứng dụng'),
                    enabled: !auth.busy,
                    onTap: () async {
                      if (defaultTargetPlatform == TargetPlatform.iOS) {
                        await showDialog<void>(
                          context: context,
                          builder: (dialog) => AlertDialog(
                            title: const Text('Đóng ứng dụng trên iPhone'),
                            content: const Text(
                              'Vuốt từ cạnh dưới màn hình lên và dừng ở giữa. Nếu máy có nút Home, nhấn nút Home hai lần. Sau đó vuốt thẻ SQB lên để đóng ứng dụng.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialog),
                                child: const Text('Đã hiểu'),
                              ),
                            ],
                          ),
                        );
                        return;
                      }
                      try {
                        await const MethodChannel('sqb.device')
                            .invokeMethod<void>('close');
                      } on MissingPluginException {
                        await SystemNavigator.pop();
                      }
                    },
                  ),
              ],
            ),
          ),
          if (auth.busy) const AppLoadingLine(),
          if (auth.session.tokens?.userId case final id?)
            Card(
              child: BackgroundSettings(
                AppScope.of(context).appearance.backgroundFor(id),
              ),
            ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.devices_outlined),
            title: const Text('Thiết bị đăng nhập'),
            trailing: const Icon(Icons.chevron_right),
            enabled: !auth.busy,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const DevicesScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Về SQB'),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'SQB',
              children: [
                const Text(
                  'Cộng đồng học tập và đóng góp ngân hàng câu hỏi cho sinh viên.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('Cài đặt')),
            body: SafeArea(child: body),
          );
  }
}
