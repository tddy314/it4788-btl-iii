import 'dart:ui';

import 'package:flutter/material.dart';

/// A single clipped blur per control group. The outer shadow stays unclipped.
class AppGlassSurface extends StatelessWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    this.overPhoto = false,
    this.corner = 32,
  });
  final Widget child;
  final bool overPhoto;
  final double corner;

  @override
  Widget build(BuildContext context) {
    final dark = overPhoto || Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(corner);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .21 : .11),
            offset: const Offset(0, 5),
            blurRadius: 16,
            spreadRadius: -3,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: dark ? const Color(0x54e0f6ff) : const Color(0x45738899),
              ),
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: overPhoto
                    ? const [Color(0x70465b73), Color(0x88122232)]
                    : dark
                    ? const [
                        Color(0xdd44484c),
                        Color(0xdd212428),
                        Color(0xe015171a),
                        Color(0xe3222529),
                        Color(0xdc373b40),
                      ]
                    : const [
                        Color(0xfaffffff),
                        Color(0xdbeaf1f6),
                        Color(0xeefaffff),
                      ],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Compact chrome with a full 48 dp tap target.
class GlassAction extends StatelessWidget {
  const GlassAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const SizedBox.square(
          dimension: 38,
          child: AppGlassSurface(child: SizedBox.expand()),
        ),
        IconButton(
          tooltip: tooltip,
          icon: icon,
          iconSize: 21,
          onPressed: onPressed,
        ),
      ],
    ),
  );
}
