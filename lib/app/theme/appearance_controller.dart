import 'package:flutter/material.dart';

import '../../core/storage/key_value_store.dart';
import 'feed_background.dart';

/// Theme is device-wide. Feed backgrounds are local to each account.
class AppearanceController extends ChangeNotifier {
  final _backgrounds = <String, FeedBackgroundController>{};
  FeedBackgroundController backgroundFor(String id) => _backgrounds.putIfAbsent(
    id,
    () => FeedBackgroundController(() => store, id),
  );
  AppearanceController(KeyValueStore store) : _store = store;
  AppearanceController.preferences();
  KeyValueStore? _store;
  KeyValueStore get store => _store ??= PreferencesKeyValueStore();
  static const storageKey = 'sqb.appearance.mode';
  ThemeMode _mode = ThemeMode.dark;
  bool _disposed = false, _saving = false;
  ThemeMode get mode => _mode;
  bool get saving => _saving;

  Future<void> restore() async {
    try {
      final saved = await store.read(storageKey);
      if (_disposed) return;
      _mode = saved == 'light' ? ThemeMode.light : ThemeMode.dark;
      notifyListeners();
    } catch (_) {
      // A preference read must not block startup or offline access.
    }
  }

  Future<bool> setMode(ThemeMode value) async {
    if (_disposed || _saving) return false;
    if (value == _mode) return true;
    _saving = true;
    notifyListeners();
    try {
      await store.write(storageKey, value.name);
      if (_disposed) return false;
      _mode = value;
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final background in _backgrounds.values) {
      background.dispose();
    }
    _disposed = true;
    super.dispose();
  }
}
