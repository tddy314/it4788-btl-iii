import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/widgets/connection_banner.dart';
import 'app_dependencies.dart';
import 'app_scope.dart';
import 'app_shell.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class SqbApp extends StatefulWidget {
  const SqbApp({
    super.key,
    required AppDependencies this.dependencies,
    this.loginBuilder,
    this.tabBuilders = const {},
    this.protectedRoutes = const {},
    this.navigatorKey,
    this.onComposePost,
    this.hasUnreadNotifications,
    this.hasUnreadMessages,
  }) : startingChild = null;
  const SqbApp.starting({super.key, required Widget child})
    : startingChild = child,
      dependencies = null,
      loginBuilder = null,
      tabBuilders = const {},
      protectedRoutes = const {},
      onComposePost = null,
      hasUnreadNotifications = null,
      hasUnreadMessages = null,
      navigatorKey = null;
  final GlobalKey<NavigatorState>? navigatorKey;
  final AppDependencies? dependencies;
  final Widget? startingChild;
  final WidgetBuilder? loginBuilder;
  final Map<AppTab, WidgetBuilder> tabBuilders;
  final Map<String, WidgetBuilder> protectedRoutes;
  final Future<void> Function(BuildContext)? onComposePost;
  final ValueListenable<bool>? hasUnreadNotifications;
  final ValueListenable<bool>? hasUnreadMessages;
  @override
  State<SqbApp> createState() => _SqbAppState();
}

class _SqbAppState extends State<SqbApp> with WidgetsBindingObserver {
  GlobalKey<NavigatorState> _fallbackNavigatorKey = GlobalKey<NavigatorState>();
  String? _navigationUserId;
  final _routes = _ShellRouteObserver();
  GlobalKey<NavigatorState> get _navigatorKey =>
      widget.navigatorKey ?? _fallbackNavigatorKey;

  Future<bool> _returnHome() async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return false;
    while (mounted && navigator.mounted && navigator.canPop()) {
      final before = _routes.current;
      await navigator.maybePop();
      // Respect PopScope (upload/send in progress or unsaved form guards).
      if (!mounted ||
          !navigator.mounted ||
          before?.isActive == true ||
          identical(before, _routes.current)) {
        return false;
      }
    }
    return mounted && navigator.mounted;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.dependencies?.connection.check());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = widget.dependencies?.appearance;
    if (appearance == null) return _buildApp(context);
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => _buildApp(context),
    );
  }

  Widget _buildApp(BuildContext context) {
    final dependencies = widget.dependencies;
    if (dependencies == null) {
      return _material(
        home: Scaffold(body: SafeArea(child: widget.startingChild!)),
      );
    }
    return AppScope(
      dependencies: dependencies,
      child: ListenableBuilder(
        listenable: dependencies.session,
        builder: (context, _) {
          final userId = dependencies.session.tokens?.userId;
          if (_navigationUserId != userId) {
            _navigationUserId = userId;
            _fallbackNavigatorKey = GlobalKey<NavigatorState>();
          }
          final router = AppRouter(
            session: dependencies.session,
            loginBuilder: widget.loginBuilder,
            tabBuilders: widget.tabBuilders,
            protectedRoutes: widget.protectedRoutes,
            onComposePost: widget.onComposePost,
            hasUnreadNotifications: widget.hasUnreadNotifications,
            hasUnreadMessages: widget.hasUnreadMessages,
          );
          // Đổi tài khoản/logout phải bỏ toàn bộ navigation stack của user cũ.
          return _material(
            key: ValueKey(dependencies.session.tokens?.userId),
            onGenerateRoute: router.onGenerateRoute,
            builder: (context, child) => ListenableBuilder(
              listenable: dependencies.connection,
              child: child,
              builder: (context, child) => Column(
                children: [
                  ConnectionBanner(connection: dependencies.connection),
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop:
                          dependencies.connection.status.name == "offline",
                      child: dependencies.session.hasSession
                          ? AppShell(
                              builders: widget.tabBuilders,
                              navigator: child ?? const SizedBox.shrink(),
                              navigatorKey: _navigatorKey,
                              onReturnHome: _returnHome,
                              onComposePost: widget.onComposePost,
                              hasUnreadNotifications:
                                  widget.hasUnreadNotifications,
                              hasUnreadMessages: widget.hasUnreadMessages,
                            )
                          : child ?? const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  MaterialApp _material({
    Key? key,
    Widget? home,
    RouteFactory? onGenerateRoute,
    TransitionBuilder? builder,
  }) => MaterialApp(
    navigatorKey: _navigatorKey,
    navigatorObservers: [_routes],
    key: key,
    title: 'SQB',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: widget.dependencies?.appearance.mode ?? ThemeMode.light,
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
    onGenerateRoute: onGenerateRoute,
    builder: builder,
  );
}

class _ShellRouteObserver extends NavigatorObserver {
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      chatOpen.value =
          _stack.whereType<PageRoute>().lastOrNull?.settings.name == '/chat' ||
          _stack.any((r) => r.settings.name == '/recovered-compose');
    });
  }

  final _stack = <Route<dynamic>>[];
  Route<dynamic>? get current => _stack.lastOrNull;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) _stack.clear();
    _stack.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.remove(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.remove(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (index < 0) return;
    if (newRoute == null) {
      _stack.removeAt(index);
    } else {
      _stack[index] = newRoute;
    }
  }
}
