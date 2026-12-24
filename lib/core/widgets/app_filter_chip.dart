import 'app_glass_surface.dart';

import 'package:flutter/material.dart';

/// A single-choice filter. Only its horizontal scroll position is adjusted.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
    this.segment = false,
    this.underline = false,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? avatar;
  final bool segment, underline;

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
          borderRadius: BorderRadius.circular(26),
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
            decoration: underline
                ? BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: selected ? scheme.secondary : Colors.transparent,
                      ),
                    ),
                  )
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(segment ? 12 : 26),
                    color: selected
                        ? (segment ? const Color(0xffabe3ff) : scheme.onSurface)
                        : segment
                        ? Colors.transparent
                        : scheme.surfaceContainerHighest,
                    boxShadow: segment && selected
                        ? const [
                            BoxShadow(color: Color(0x5096dfff), blurRadius: 9),
                          ]
                        : null,
                  ),
            constraints: const BoxConstraints(minHeight: 44),
            alignment: segment || underline ? Alignment.center : null,
            padding: EdgeInsets.symmetric(
              horizontal: segment ? 10 : 13,
              vertical: 8,
            ),
            child: IconTheme.merge(
              data: IconThemeData(
                color: selected && !underline
                    ? (segment ? Colors.black : scheme.surface)
                    : selected
                    ? scheme.onSurface
                    : (segment || underline
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface),
                size: 18,
              ),
              child: DefaultTextStyle(
                style: Theme.of(context).textTheme.labelLarge!.copyWith(
                  color: selected && !underline
                      ? (segment ? Colors.black : scheme.surface)
                      : selected
                      ? scheme.onSurface
                      : (segment || underline
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface),
                  fontSize: segment ? 13 : 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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

/// Let filters scroll when translated labels or large text need more room.
class GlassFilters<T> extends StatelessWidget {
  const GlassFilters({
    super.key,
    required this.options,
    required this.label,
    required this.selected,
    required this.choose,
    this.underline = false,
  });
  final List<T> options;
  final String Function(T) label;
  final T selected;
  final ValueChanged<T> choose;
  final bool underline;
  @override
  Widget build(BuildContext context) {
    final strip = LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: c.maxWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final value in options)
                AppFilterChip(
                  label: Text(label(value), softWrap: false),
                  selected: value == selected,
                  segment: !underline,
                  underline: underline,
                  onSelected: (_) => choose(value),
                ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: underline ? 4 : 14,
        vertical: 8,
      ),
      child: underline
          ? strip
          : AppGlassSurface(
              corner: 16,
              child: Padding(padding: const EdgeInsets.all(3), child: strip),
            ),
    );
  }
}
