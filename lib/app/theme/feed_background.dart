import 'package:flutter/material.dart';

import '../../core/storage/key_value_store.dart';

enum FeedBackground {
  court('Sân bóng'),
  forest('Bình minh'),
  glass('Kính xanh');

  const FeedBackground(this.label);
  final String label;
  Alignment get alignment =>
      this == court ? const Alignment(0, -.8) : Alignment.center;
  String get asset => this == glass
      ? 'assets/backgrounds/glass.png'
      : 'assets/backgrounds/$name.jpg';
}

class FeedBackgroundController extends ChangeNotifier {
  FeedBackgroundController(this._store, String id)
    : _key = 'sqb.appearance.background.$id' {
    ready = _restore();
  }
  final KeyValueStore Function() _store;
  final String _key;
  late final Future<void> ready;
  bool _disposed = false;
  bool _busy = true;
  bool _enabled = true;
  FeedBackground _choice = FeedBackground.glass;
  bool get busy => _busy;
  bool get enabled => _enabled;
  FeedBackground get choice => _choice;

  Future<void> _restore() async {
    try {
      final saved = await _store().read(_key);
      for (final item in FeedBackground.values) {
        if (saved == item.name || saved == 'off:${item.name}') {
          _choice = item;
          _enabled = saved == item.name;
          break;
        }
      }
    } catch (_) {
      // Keep the plain feed available even if preferences are unavailable.
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> save(bool enabled, FeedBackground choice) async {
    if (_busy || _disposed) return false;
    _busy = true;
    notifyListeners();
    try {
      await _store().write(_key, enabled ? choice.name : 'off:${choice.name}');
      _enabled = enabled;
      _choice = choice;
      return true;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class FeedBanner extends StatelessWidget {
  const FeedBanner(this.controller, {super.key});
  final FeedBackgroundController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (!controller.enabled) return const SizedBox.shrink();
      final color = Theme.of(context).scaffoldBackgroundColor;
      return Container(
        height: (MediaQuery.sizeOf(context).height * .18).clamp(108.0, 162.0),
        foregroundDecoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xe6000305),
              color.withValues(alpha: 0),
              color.withValues(alpha: 0),
              color,
            ],
            stops: const [0, .46, .65, 1],
          ),
        ),
        child: Image.asset(
          controller.choice.asset,
          alignment: controller.choice.alignment,
          fit: BoxFit.cover,
          width: double.infinity,
          excludeFromSemantics: true,
        ),
      );
    },
  );
}
