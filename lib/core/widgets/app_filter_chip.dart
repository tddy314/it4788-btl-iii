import 'package:flutter/material.dart';

/// A single-choice filter. Only its horizontal scroll position is adjusted.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      enabled: onSelected != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onSelected == null
              ? null
              : () {
                  onSelected!(!selected);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!context.mounted) return;
                    final scrollable = Scrollable.maybeOf(
                      context,
                      axis: Axis.horizontal,
                    );
                    final target = context.findRenderObject();
                    if (scrollable == null ||
                        target == null ||
                        !target.attached) {
                      return;
                    }
                    scrollable.position.ensureVisible(
                      target,
                      alignment: .5,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                    );
                  });
                },
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: selected ? scheme.onSurface : null,
              gradient: selected
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        scheme.surface,
                        scheme.surfaceContainerHighest.withValues(alpha: .72),
                      ],
                    ),
              border: Border.all(
                color: selected
                    ? scheme.onSurface.withValues(alpha: .5)
                    : scheme.outlineVariant,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: IconTheme.merge(
              data: IconThemeData(
                color: selected ? scheme.surface : scheme.onSurface,
                size: 18,
              ),
              child: DefaultTextStyle(
                style: Theme.of(context).textTheme.labelLarge!.copyWith(
                  color: selected ? scheme.surface : scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (avatar != null) ...[avatar!, const SizedBox(width: 6)],
                    label,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
