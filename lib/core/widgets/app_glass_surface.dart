import 'dart:ui';

import 'package:flutter/material.dart';

/// Blur stays clipped to the small toolbar/lens area.
class AppGlassSurface extends StatelessWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    this.highlight = false,
  });
  final Widget child;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = dark ? const Color(0xff24242c) : const Color(0xffe4e4ee);
    final radius = BorderRadius.circular(highlight ? 22 : 30);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: highlight ? 16 : 24,
          sigmaY: highlight ? 16 : 24,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: highlight
                  ? [
                      Colors.white.withValues(alpha: dark ? .20 : .85),
                      tint.withValues(alpha: dark ? .58 : .48),
                    ]
                  : [
                      Theme.of(context).colorScheme.surface
                          .withValues(alpha: dark ? .44 : .50),
                      tint.withValues(alpha: dark ? .62 : .58),
                    ],
            ),
            border: Border.all(
              color: (dark ? Colors.white : const Color(0xffbcbccc)).withValues(
                alpha: highlight ? .48 : .22,
              ),
            ),
            boxShadow: highlight
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .24 : .09),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}
