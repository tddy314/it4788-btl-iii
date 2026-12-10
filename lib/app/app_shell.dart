import '../core/widgets/app_glass_surface.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import '../core/widgets/app_states.dart';

enum AppTab { feed, questionBank, friends, notifications, profile, messages }

/// Chỉ khung điều hướng. Các feature cung cấp nội dung qua builders.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.builders = const {},
    this.onComposePost,
    this.hasUnreadNotifications,
    this.hasUnreadMessages,
    this.navigator,
    this.navigatorKey,
    this.onReturnHome,
  });
  final Map<AppTab, WidgetBuilder> builders;
  final Future<void> Function(BuildContext)? onComposePost;
  final ValueListenable<bool>? hasUnreadNotifications;
  final ValueListenable<bool>? hasUnreadMessages;

  /// When supplied, the bar surrounds the entire authenticated route stack.
  final Widget? navigator;
  final GlobalKey<NavigatorState>? navigatorKey;
  final Future<bool> Function()? onReturnHome;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selected = 0;
  final _visited = <int>{0};
  final _pages = <AppTab, Widget>{};
  bool _composing = false;
  bool _switching = false;
  static const _destinations = <AppTab?>[
    AppTab.feed,
    AppTab.questionBank,
    AppTab.friends,
    null,
    AppTab.notifications,
    AppTab.messages,
    AppTab.profile,
  ];

  Future<void> _compose() async {
    if (_composing || widget.onComposePost == null) return;
    setState(() => _composing = true);
    try {
      final routeContext =
          widget.navigatorKey?.currentState?.overlay?.context ?? context;
      await widget.onComposePost!(routeContext);
    } finally {
      if (mounted) setState(() => _composing = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pages.clear();
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pages.removeWhere(
      (tab, _) => oldWidget.builders[tab] != widget.builders[tab],
    );
  }

  Widget _page(AppTab tab, BuildContext pageContext) => _pages.putIfAbsent(
    tab,
    () =>
        widget.builders[tab]?.call(pageContext) ??
        const AppEmptyState(message: 'Nội dung sẽ được hiển thị tại đây.'),
  );
  static const _labels = [
    'Bảng tin',
    'Ngân hàng',
    'Bạn bè',
    'Thông báo',
    'Cá nhân',
    'Tin nhắn',
  ];
  static const _icons = [
    Icons.home_outlined,
    Icons.menu_book_outlined,
    Icons.people_outline,
    Icons.favorite_border_rounded,
    Icons.person_outline,
    Icons.chat_bubble_outline_rounded,
  ];
  static const _selectedIcons = [
    Icons.home_rounded,
    Icons.menu_book_rounded,
    Icons.people_rounded,
    Icons.favorite_rounded,
    Icons.person_rounded,
    Icons.chat_bubble_rounded,
  ];

  Widget _navigationIcon(AppTab tab, {required bool selected}) {
    final icon = Icon(
      (selected ? _selectedIcons : _icons)[tab.index],
      size: 25,
      color: selected
          ? Theme.of(context).colorScheme.onSurface
          : Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final unread = switch (tab) {
      AppTab.notifications => widget.hasUnreadNotifications,
      AppTab.messages => widget.hasUnreadMessages,
      _ => null,
    };
    if (unread == null) return icon;
    return ValueListenableBuilder<bool>(
      valueListenable: unread,
      child: icon,
      builder: (context, hasUnread, child) => Semantics(
        label: hasUnread
            ? (tab == AppTab.messages
                  ? 'Có tin nhắn chưa đọc'
                  : 'Có thông báo chưa đọc')
            : null,
        child: Badge(
          isLabelVisible: hasUnread,
          backgroundColor: const Color(0xFFEF3340),
          smallSize: 7,
          offset: const Offset(2, -2),
          child: child!,
        ),
      ),
    );
  }

  Widget _home(BuildContext context, {bool includeBar = false}) => Scaffold(
    extendBody: true,
    appBar:
        _selected == AppTab.notifications.index ||
            _selected == AppTab.messages.index
        ? null
        : AppBar(
            title: _selected == 0
                ? const Text(
                    'SQB',
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                    ),
                  )
                : Text(_labels[_selected]),
            actions: [
              IconButton(
                tooltip: 'Đoạn chat',
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 22),
                onPressed: () =>
                    Navigator.of(context).pushNamed('/conversations'),
              ),
              const SizedBox(width: 12),
            ],
          ),
    body: IndexedStack(
      index: _selected,
      children: [
        for (final tab in AppTab.values)
          if (!_visited.contains(tab.index))
            const SizedBox.shrink()
          else
            TickerMode(
              enabled: tab.index == _selected,
              child: tab == AppTab.feed
                  ? _page(tab, context)
                  : SafeArea(top: false, child: _page(tab, context)),
            ),
      ],
    ),
    bottomNavigationBar: includeBar ? _bar(context) : null,
  );

  Future<void> _select(AppTab tab) async {
    if (_switching || _composing) return;
    _switching = true;
    try {
      if (widget.onReturnHome != null && !await widget.onReturnHome!()) return;
      if (!mounted || tab.index == _selected) return;
      setState(() {
        _selected = tab.index;
        _visited.add(tab.index);
      });
    } finally {
      _switching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.navigator == null) return _home(context, includeBar: true);
    return Overlay.wrap(
      child: _AppShellScope(
        shell: this,
        selected: _selected,
        child: Scaffold(
          extendBody: true,
          body: widget.navigator,
          bottomNavigationBar: _bar(context),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(8, 0, 8, 8),
    child: AppGlassSurface(
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            AnimatedPositioned(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 340),
              curve: Curves.easeOutCubic,
              left:
                  _destinations.indexOf(AppTab.values[_selected]) *
                      constraints.maxWidth /
                      7 +
                  5,
              top: 8,
              width: constraints.maxWidth / 7 - 10,
              height: 44,
              child: IgnorePointer(
                child: AppGlassSurface(
                  highlight: true,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            NavigationBar(
              backgroundColor: Colors.transparent,
              height: 60,
              animationDuration: Duration.zero,
              selectedIndex: _destinations.indexOf(AppTab.values[_selected]),
              onDestinationSelected: (index) {
                final tab = _destinations[index];
                if (tab == null) {
                  _compose();
                  return;
                }
                _select(tab);
              },
              destinations: [
                for (final tab in _destinations)
                  if (tab == null)
                    NavigationDestination(
                      enabled: !_composing && widget.onComposePost != null,
                      icon: Container(
                        width: 42,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          size: 29,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      label: 'Tạo bài viết',
                      tooltip: 'Tạo bài viết',
                    )
                  else
                    NavigationDestination(
                      icon: _navigationIcon(tab, selected: false),
                      selectedIcon: _navigationIcon(tab, selected: true),
                      label: _labels[tab.index],
                      tooltip: _labels[tab.index],
                    ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Home route stays below the persistent bar, so ordinary Navigator pushes
/// (including feature-owned routes) keep the same navigation and unread badges.
class AppShellHome extends StatelessWidget {
  const AppShellHome({super.key});
  @override
  Widget build(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_AppShellScope>()!
      .shell
      ._home(context);
}

class _AppShellScope extends InheritedWidget {
  const _AppShellScope({
    required this.shell,
    required this.selected,
    required super.child,
  });
  final _AppShellState shell;
  final int selected;
  @override
  bool updateShouldNotify(_AppShellScope oldWidget) => true;
}
