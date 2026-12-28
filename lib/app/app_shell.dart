import '../core/widgets/app_glass_surface.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import '../core/widgets/app_states.dart';

enum AppTab { feed, questionBank, friends, notifications, profile, messages }

/// Chỉ khung điều hướng. Các feature cung cấp nội dung qua builders.
final chatOpen = ValueNotifier(false);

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

  /// Only the root tab content delegates horizontal paging to the shell.
  static ScrollPhysics? nestedTabPhysics(BuildContext context) =>
      context.findAncestorWidgetOfExactType<_HomeSwipe>() == null
      ? null
      : const NeverScrollableScrollPhysics();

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
  static const _destinations = <AppTab>[
    AppTab.feed,
    AppTab.questionBank,
    AppTab.friends,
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
    Icons.notifications_none_rounded,
    Icons.person_outline,
    Icons.chat_bubble_outline_rounded,
  ];
  static const _selectedIcons = [
    Icons.home_rounded,
    Icons.menu_book_rounded,
    Icons.people_rounded,
    Icons.notifications_rounded,
    Icons.person_rounded,
    Icons.chat_bubble_rounded,
  ];

  Widget _navigationIcon(AppTab tab, {required bool selected}) {
    final icon = Icon(
      (selected ? _selectedIcons : _icons)[tab.index],
      size: 24,
      color: selected
          ? const Color(0xff092637)
          : Theme.of(context).colorScheme.onSurface,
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

  Widget _home(BuildContext context, {bool includeBar = false}) => _HomeSwipe(
    onStep: (step) {
      final next = _destinations.indexOf(AppTab.values[_selected]) + step;
      if (next < 0 ||
          next >= _destinations.length ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      _select(_destinations[next]);
    },
    child: Scaffold(
      appBar:
          _selected == AppTab.feed.index ||
              _selected == AppTab.profile.index ||
              _selected == AppTab.notifications.index ||
              _selected == AppTab.messages.index
          ? null
          : AppBar(
              centerTitle: true,

              title: Text(
                _labels[_selected],
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              actions: [
                GlassAction(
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
                child: tab == AppTab.feed || tab == AppTab.profile
                    ? SafeArea(
                        top: Theme.of(context).brightness != Brightness.light,
                        bottom: false,
                        child: _page(tab, context),
                      )
                    : SafeArea(top: false, child: _page(tab, context)),
              ),
        ],
      ),
      bottomNavigationBar: includeBar ? _bar(context) : null,
    ),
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
          resizeToAvoidBottomInset: false,
          body: widget.navigator,
          bottomNavigationBar: ValueListenableBuilder<bool>(
            valueListenable: chatOpen,
            builder: (context, open, _) =>
                open ? const SizedBox.shrink() : _bar(context),
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context) {
    final index = _destinations.indexOf(AppTab.values[_selected]);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final height = compact ? 50.0 : 52.0;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(compact ? 5 : 12, 6, compact ? 5 : 12, 8),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Row(
            children: [
              Expanded(
                child: AppGlassSurface(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final step = constraints.maxWidth / _destinations.length;
                      final diameter = (step - 4).clamp(0.0, 42.0);
                      return Stack(
                        children: [
                          AnimatedPositioned(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            left: (index + .5) * step - diameter / 2,
                            top: (height - diameter) / 2,
                            width: diameter,
                            height: diameter,
                            child: const IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0x508bd9ff),
                                      blurRadius: 10,
                                    ),
                                  ],
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xffc2eaff),
                                      Color(0xff86c7e9),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          NavigationBar(
                            backgroundColor: Colors.transparent,
                            surfaceTintColor: Colors.transparent,
                            indicatorColor: Colors.transparent,
                            labelBehavior:
                                NavigationDestinationLabelBehavior.alwaysHide,
                            elevation: 0,
                            height: height,
                            animationDuration: Duration.zero,
                            selectedIndex: index,
                            onDestinationSelected: (i) =>
                                _select(_destinations[i]),
                            destinations: [
                              for (final tab in _destinations)
                                NavigationDestination(
                                  icon: _navigationIcon(tab, selected: false),
                                  selectedIcon: _navigationIcon(
                                    tab,
                                    selected: true,
                                  ),
                                  label: _labels[tab.index],
                                  tooltip: _labels[tab.index],
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              SizedBox(width: compact ? 6 : 10),
              AppGlassSurface(
                child: SizedBox.square(
                  dimension: height,
                  child: IconButton(
                    onPressed: _composing || widget.onComposePost == null
                        ? null
                        : _compose,
                    tooltip: 'Tạo bài viết',
                    icon: const Icon(Icons.add_rounded, size: 29),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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

class _HomeSwipe extends StatefulWidget {
  const _HomeSwipe({required this.onStep, required this.child});
  final ValueChanged<int> onStep;
  final Widget child;
  @override
  State<_HomeSwipe> createState() => _HomeSwipeState();
}

class _HomeSwipeState extends State<_HomeSwipe> {
  double distance = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    excludeFromSemantics: true,
    onHorizontalDragStart: (_) => distance = 0,
    onHorizontalDragUpdate: (details) => distance += details.delta.dx,
    onHorizontalDragEnd: (details) {
      final velocity = details.primaryVelocity ?? 0;
      final threshold = (MediaQuery.sizeOf(context).width * .17).clamp(
        48.0,
        96.0,
      );
      final flick =
          velocity.abs() > 550 &&
          distance.abs() >= 14 &&
          velocity * distance > 0;
      if (!flick && distance.abs() < threshold) return;
      if (velocity * distance < 0 && velocity.abs() > 550) return;
      widget.onStep(distance < 0 ? 1 : -1);
    },
    child: widget.child,
  );
}
