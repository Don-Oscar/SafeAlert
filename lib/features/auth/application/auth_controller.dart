import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/auth_repository.dart';

enum AuthPhase { loading, setupRequired, failed, ready }

class AuthController extends ChangeNotifier {
  AuthController({
    required Future<AuthRepository> Function() createRepository,
    required bool configured,
  }) : _createRepository = createRepository,
       phase = configured ? AuthPhase.loading : AuthPhase.setupRequired;

  final Future<AuthRepository> Function() _createRepository;
  AuthRepository? _repository;
  StreamSubscription<AuthProfile?>? _subscription;
  AuthPhase phase;
  AuthProfile? user;
  String? message;
  bool busy = false;
  bool awaitingGoogle = false;
  bool _disposed = false;
  bool _starting = false;
  int _revision = 0;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    if (_starting || _disposed || phase == AuthPhase.setupRequired) return;
    _starting = true;
    phase = AuthPhase.loading;
    message = null;
    _notify();
    try {
      _repository ??= await _createRepository();
      if (_disposed) return;
      _subscription ??= _repository!.userChanges.listen(
        (profile) {
          _revision++;
          user = profile;
          if (phase != AuthPhase.loading) phase = AuthPhase.ready;
          if (profile != null) {
            awaitingGoogle = false;
            message = null;
          }
          _notify();
        },
        onError: (Object error) {
          _revision++;
          user = null;
          phase = AuthPhase.failed;
          awaitingGoogle = false;
          message =
              'No pudimos recuperar tu sesión. Revisa tu conexión y reintenta.';
          _notify();
        },
      );
      final revision = _revision;
      final restored = await _repository!.restoreSession();
      if (_disposed) return;
      if (revision == _revision) user = restored;
      // A stream failure must remain visible until a successful retry.
      if (phase != AuthPhase.failed) phase = AuthPhase.ready;
    } catch (_) {
      if (_disposed) return;
      user = null;
      phase = AuthPhase.failed;
      message =
          'No pudimos recuperar tu sesión. Revisa tu conexión y reintenta.';
    } finally {
      _starting = false;
      _notify();
    }
  }

  Future<void> signIn() async {
    if (busy || awaitingGoogle || phase != AuthPhase.ready || user != null) {
      return;
    }
    busy = true;
    message = null;
    _notify();
    try {
      final launched = await _repository!.signInWithGoogle().timeout(
        const Duration(seconds: 15),
      );
      if (_disposed) return;
      if (!launched) throw StateError('Browser unavailable');
      if (user == null) {
        awaitingGoogle = true;
        message =
            'Completa el acceso en el navegador. Si lo cerraste, puedes volver a intentarlo.';
      }
    } catch (_) {
      message =
          'No pudimos abrir Google. Revisa tu conexión y vuelve a intentarlo.';
    } finally {
      busy = false;
      _notify();
    }
  }

  void retryGoogle() {
    awaitingGoogle = false;
    message = null;
    _notify();
  }

  Future<void> signOut() async {
    if (busy || user == null) return;
    busy = true;
    message = null;
    _notify();
    try {
      await _repository!.signOut().timeout(const Duration(seconds: 15));
      user = null;
      awaitingGoogle = false;
    } catch (_) {
      message =
          'No se pudo completar el cierre de sesión. Revisa tu conexión y reintenta.';
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
