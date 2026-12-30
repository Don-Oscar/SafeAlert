import 'dart:async';
import 'package:safealert/features/auth/domain/auth_repository.dart';

const testProfile = AuthProfile(
  id: 'user-1',
  name: 'Persona de prueba',
  email: 'prueba@example.com',
);

class FakeAuthRepository implements AuthRepository {
  final changes = StreamController<AuthProfile?>.broadcast();
  AuthProfile? restored;
  bool failRestore = false;
  bool failLogin = false;
  bool failSignOut = false;
  int loginCalls = 0;
  Completer<bool>? pendingLogin;
  @override
  Stream<AuthProfile?> get userChanges => changes.stream;
  @override
  Future<AuthProfile?> restoreSession() async {
    if (failRestore) throw StateError('Network');
    return restored;
  }

  @override
  Future<bool> signInWithGoogle() async {
    loginCalls++;
    if (failLogin) throw StateError('Browser');
    return pendingLogin == null ? true : pendingLogin!.future;
  }

  @override
  Future<void> signOut() async {
    if (failSignOut) throw StateError('Network');
    changes.add(null);
  }
}
