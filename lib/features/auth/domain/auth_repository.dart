class AuthProfile {
  const AuthProfile({
    required this.id,
    required this.name,
    this.email,
    this.photoUrl,
  });
  final String id;
  final String name;
  final String? email;
  final String? photoUrl;
}

abstract interface class AuthRepository {
  Stream<AuthProfile?> get userChanges;
  Future<AuthProfile?> restoreSession();
  Future<bool> signInWithGoogle();
  Future<void> signOut();
}
