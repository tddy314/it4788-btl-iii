import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app/app.dart';
import 'app/app_dependencies.dart';
import 'app/app_shell.dart';
import 'core/widgets/app_states.dart';
import 'features/auth/auth_application.dart';
import 'features/chat/chat_feature.dart';
import 'features/feed/feed_screen.dart';
import 'features/notifications/notifications_feature.dart';
import 'features/posts/post_routes.dart';
import 'features/posts/post_composer_sheet.dart';
import 'features/settings/presentation/push_settings_screen.dart';
import 'features/settings/settings_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Inter',
    ], await rootBundle.loadString('assets/fonts/OFL-Inter.txt'));
  });
  runApp(const AppBootstrap());
}

class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key});
  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  late Future<AppDependencies> _dependencies = _create();
  AppDependencies? _resolved;

  Future<AppDependencies> _create() async {
    final dependencies = await AppDependencies.create();
    if (!mounted) {
      dependencies.dispose();
    } else {
      _resolved = dependencies;
    }
    return dependencies;
  }

  @override
  void dispose() {
    _resolved?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AppDependencies>(
    future: _dependencies,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return AuthApplication(
          dependencies: snapshot.requireData,
          onComposePost: (context) async {
            final id = await showPostComposer(context);
            if (id == null ||
                !context.mounted ||
                !snapshot.requireData.session.hasSession) {
              return;
            }
            await Navigator.of(context)
                .pushNamed(PostRoutes.detail, arguments: {'postId': id});
          },
          tabBuilders: {
            AppTab.feed: (_) => const FeedScreen(),
            AppTab.notifications: (_) => const NotificationsTab(),
            AppTab.messages: (_) => const ConversationsScreen(),
          },
          protectedRoutes: {
            ...PostRoutes.routes,
            '/conversations': (_) => const ConversationsScreen(),
            '/chat': (_) => const ChatDetailScreen(),
            SettingsRoutes.pushSettings: (_) => const PushSettingsScreen(),
          },
        );
      }
      return SqbApp.starting(
        child: snapshot.hasError
            ? AppErrorState(
                message: 'Không thể khởi tạo ứng dụng. Vui lòng thử lại.',
                onRetry: () => setState(() {
                  _dependencies = _create();
                }),
              )
            : const AppLoadingState(message: 'Đang mở ứng dụng…'),
      );
    },
  );
}
