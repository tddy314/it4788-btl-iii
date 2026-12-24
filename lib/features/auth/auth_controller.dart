import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../core/errors/app_failure.dart';
import '../../core/network/connection_monitor.dart';
import '../../core/storage/session_store.dart';
import 'auth_repository.dart';
import 'auth_validation.dart';

/// Sống cùng app, không cùng màn login. Không lưu password hoặc log token.
class AuthController extends ChangeNotifier {
  AuthController({
    required this.repository,
    required this.session,
    this.beforeLogout,
  });
  final Future<void> Function(CancelToken)? beforeLogout;
  final AuthRepository repository;
  final SessionStore session;
  bool busy = false;
  String? message;
  CancelToken? _loginCancel;
  bool _disposed = false;

  Future<void> login(String email, String password) async {
    if (busy || _disposed) return;
    message = AuthValidation.email(email) ?? AuthValidation.password(password);
    if (message != null) {
      notifyListeners();
      return;
    }
    busy = true;
    _loginCancel = CancelToken();
    notifyListeners();
    try {
      final tokens = await repository.login(
        email,
        password,
        cancelToken: _loginCancel,
      );
      if (_disposed || _loginCancel!.isCancelled) return;
      await session.save(tokens);
    } on AppFailure catch (error) {
      message = error.kind == FailureKind.cancelled ? null : error.message;
    } catch (_) {
      message = 'Không thể lưu phiên đăng nhập. Vui lòng thử lại.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Mạng lỗi giữ phiên. Chỉ kết quả refresh xác thực bị từ chối mới hết phiên.
  Future<SessionTokens> refresh(SessionTokens current) async {
    try {
      return await repository.refresh(current);
    } on AppFailure catch (error) {
      if ((error.kind == FailureKind.unauthorized ||
              error.kind == FailureKind.forbidden) &&
          identical(session.tokens, current)) {
        message = 'Phiên đăng nhập đã kết thúc. Vui lòng đăng nhập lại.';
        await session.clear();
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    if (busy || _disposed || !session.hasSession) return;
    final generation = session.generation;
    busy = true;
    message = null;
    notifyListeners();
    var serverConfirmed = false;
    try {
      if (repository.api.connection.status != ConnectionStatus.offline) {
        final unregister = beforeLogout;
        if (unregister != null) await _tryLogoutStep(unregister);
        if (session.generation != generation) return;
        serverConfirmed = await _tryLogoutStep(
          (cancel) => repository.logout(cancelToken: cancel),
        );
      }
      if (session.generation != generation) return;
      message = serverConfirmed ? null : 'Đã đăng xuất trên thiết bị này.';
      await session.clear();
    } catch (_) {
      message = 'Không thể xóa phiên đã lưu trên thiết bị.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> _tryLogoutStep(
    Future<void> Function(CancelToken) operation,
  ) async {
    final cancel = CancelToken();
    try {
      await operation(cancel).timeout(const Duration(seconds: 2));
      return true;
    } catch (_) {
      return false;
    } finally {
      cancel.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _loginCancel?.cancel();
    super.dispose();
  }
}
