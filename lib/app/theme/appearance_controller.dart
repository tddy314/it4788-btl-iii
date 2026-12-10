import 'package:flutter/material.dart';

import '../../core/storage/key_value_store.dart';

/// A device preference; contains no account or session data.
class AppearanceController extends ChangeNotifier {
  AppearanceController(KeyValueStore store) : _store = store;
  AppearanceController.preferences();
  KeyValueStore? _store;
  KeyValueStore get store => _store ??= PreferencesKeyValueStore();
  static const storageKey = 'sqb.appearance.mode';
  ThemeMode _mode = ThemeMode.light;
  bool _disposed = false, _saving = false;
  ThemeMode get mode => _mode;
  bool get saving => _saving;

  Future<void> restore() async {
    try {
      final saved = await store.read(storageKey);
      if (_disposed) return;
      _mode = saved == 'dark' ? ThemeMode.dark : ThemeMode.light;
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
    _disposed = true;
    super.dispose();
  }
}
