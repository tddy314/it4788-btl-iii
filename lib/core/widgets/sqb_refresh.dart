import 'package:flutter/material.dart';

class SqbRefresh extends StatefulWidget {
  const SqbRefresh({super.key, required this.child, required this.onRefresh});
  final Widget child;
  final RefreshCallback onRefresh;
  @override
  State<SqbRefresh> createState() => _SqbRefreshState();
}

class _SqbRefreshState extends State<SqbRefresh>
    with SingleTickerProviderStateMixin {
  RefreshIndicatorStatus? _status;
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _update(RefreshIndicatorStatus? next) {
    if (!mounted) return;
    if (next == RefreshIndicatorStatus.refresh &&
        !MediaQuery.disableAnimationsOf(context)) {
      _turn.repeat();
    } else {
      _turn.reset();
    }
    setState(() => _status = next);
  }

  @override
  Widget build(BuildContext context) {
    final loading = _status == RefreshIndicatorStatus.refresh;
    final visible =
        loading ||
        _status == RefreshIndicatorStatus.drag ||
        _status == RefreshIndicatorStatus.armed ||
        _status == RefreshIndicatorStatus.snap;
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        RefreshIndicator.noSpinner(
          onStatusChange: _update,
          onRefresh: () async {
            // Flutter does not notify onStatusChange when snap becomes refresh.
            _update(RefreshIndicatorStatus.refresh);
            try {
              await widget.onRefresh();
            } finally {
              _update(null);
            }
          },
          child: widget.child,
        ),
        if (visible)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Material(
                  elevation: 3,
                  color: colors.surfaceContainerHigh,
                  shape: CircleBorder(
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: RotationTransition(
                      turns: _turn,
                      child: AnimatedRotation(
                        turns: _status == RefreshIndicatorStatus.armed
                            ? 0.5
                            : 0,
                        duration: const Duration(milliseconds: 160),
                        child: Icon(
                          loading
                              ? Icons.refresh_rounded
                              : Icons.arrow_downward_rounded,
                          color: colors.primary,
                          semanticLabel: loading
                              ? 'Đang tải lại'
                              : _status == RefreshIndicatorStatus.armed
                              ? 'Thả để tải lại'
                              : 'Kéo để tải lại',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
