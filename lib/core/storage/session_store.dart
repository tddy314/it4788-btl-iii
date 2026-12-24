import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'key_value_store.dart';

class SessionTokens {
  const SessionTokens({
    required this.userId,
    required this.accessToken,
    required this.refreshToken,
    this.nativeAuth = false,
  });
  final String userId;
  final String accessToken;
  final String refreshToken;
  // Missing in older records: keep legacy tokens on their original endpoint.
  final bool nativeAuth;
  Map<String, Object> toJson() => {
    'user_id': userId,
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'native_auth': nativeAuth,
  };
  static SessionTokens fromJson(Map<String, dynamic> json) {
    final userId = json['user_id'];
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    if (json.containsKey('native_auth') && json['native_auth'] is! bool) {
      throw const FormatException('Invalid saved session channel');
    }
    if (userId is! String ||
        userId.isEmpty ||
        access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty) {
      throw const FormatException('Invalid saved session');
    }
    return SessionTokens(
      userId: userId,
      accessToken: access,
      refreshToken: refresh,
      nativeAuth: json['native_auth'] == true,
    );
  }
}

/// Một record tránh lệch cặp token. Không kiểm tra mạng khi khôi phục phiên.
class SessionStore extends ChangeNotifier {
  SessionStore(this._storage);
  final KeyValueStore _storage;
  static const _key = 'sqb.session.v1';
  SessionTokens? _tokens;
  int _revision = 0;
  int _generation = 0;
  bool _disposed = false;
  Future<void>? _writes;
  SessionTokens? get tokens => _tokens;

  /// Changes on logout or account replacement, including a fresh login with
  /// the same user ID after logout. Refreshing the active tokens keeps it.
  int get generation => _generation;
  bool get hasSession => _tokens != null;
  Future<void> restore() async {
    final revision = _revision;
    final raw = await _storage.read(_key);
    if (revision != _revision || raw == null || raw.isEmpty) return;
    try {
      _replace(SessionTokens.fromJson(jsonDecode(raw) as Map<String, dynamic>));
    } on FormatException {
      await _persist(_erase);
    } on TypeError {
      await _persist(_erase);
    }
  }

  Future<void> save(SessionTokens tokens) async {
    SessionTokens.fromJson(tokens.toJson());
    final revision = ++_revision;
    await _persist(() => _storage.write(_key, jsonEncode(tokens.toJson())));
    if (revision != _revision) return;
    _replace(tokens);
  }

  Future<void> clear() async {
    ++_revision;
    _replace(null);
    await _persist(_erase);
  }

  void _replace(SessionTokens? next) {
    if (_tokens?.userId != next?.userId) ++_generation;
    _tokens = next;
    if (!_disposed) notifyListeners();
  }

  Future<void> _erase() async {
    try {
      await _storage.remove(_key);
    } catch (_) {
      // Overwrite the credential record if the storage backend cannot delete it.
      await _storage.write(_key, '');
    }
  }

  Future<void> _persist(Future<void> Function() operation) {
    final next = _writes?.then((_) => operation()) ?? operation();
    _writes = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  @override
  void dispose() {
    _disposed = true;
    ++_revision;
    super.dispose();
  }
}
