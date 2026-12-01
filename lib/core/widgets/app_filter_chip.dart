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
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: selected
              ? [scheme.onSurface, scheme.onSurface.withValues(alpha: .78)]
              : [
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
      child: ChoiceChip(
        // RawChip's canvas stays opaque even with transparent Ink.
        color: WidgetStatePropertyAll(
          selected ? scheme.onSurface : scheme.surfaceContainerHighest,
        ),
        side: BorderSide.none,
        label: label,
        avatar: avatar,
        selected: selected,
        onSelected: onSelected == null
            ? null
            : (value) {
                onSelected!(value);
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
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                  );
                });
              },
      ),
    );
  }
}
