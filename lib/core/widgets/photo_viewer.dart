import 'package:flutter/material.dart';

class PhotoCloseButton extends StatelessWidget {
  const PhotoCloseButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: 'Đóng ảnh',
    style: IconButton.styleFrom(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      shape: const CircleBorder(),
    ),
    onPressed: () => Navigator.of(context).maybePop(),
    icon: const Icon(Icons.close_rounded),
  );
}

class SwipePhoto extends StatefulWidget {
  const SwipePhoto({super.key, required this.child});
  final Widget child;
  @override
  State<SwipePhoto> createState() => _SwipePhotoState();
}

class _SwipePhotoState extends State<SwipePhoto> {
  final _zoom = TransformationController();
  Offset? _start;
  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      _start = _start == null && _zoom.value.getMaxScaleOnAxis() <= 1.01
          ? e.position
          : null;
    },
    onPointerCancel: (_) => _start = null,
    onPointerUp: (e) {
      final start = _start;
      _start = null;
      if (start == null || _zoom.value.getMaxScaleOnAxis() > 1.01) return;
      final delta = e.position - start;
      if (delta.dy > 86 && delta.dy > delta.dx.abs() * 1.5) {
        Navigator.of(context).maybePop();
      }
    },
    child: InteractiveViewer(
      transformationController: _zoom,
      minScale: 1,
      maxScale: 5,
      child: Center(child: widget.child),
    ),
  );
}
