import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/config/app_config.dart';
import '../domain/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this.client);
  final SupabaseClient client;

  static Future<AuthRepository> create(AppConfig config) async {
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publicKey,
      debug: false,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
    return SupabaseAuthRepository(Supabase.instance.client);
  }

  AuthProfile? _profile(Session? session) {
    if (session == null || session.isExpired) return null;
    final user = session.user;
    final metadata = user.userMetadata ?? {};
    final name = metadata['full_name'] ?? metadata['name'];
    final photo = metadata['avatar_url'] ?? metadata['picture'];
    final photoUri = photo is String ? Uri.tryParse(photo) : null;
    return AuthProfile(
      id: user.id,
      name: name is String && name.trim().isNotEmpty
          ? name.trim()
          : 'Tu cuenta',
      email: user.email,
      photoUrl: photoUri?.scheme == 'https' && photoUri!.host.isNotEmpty
          ? photo
          : null,
    );
  }

  @override
  Stream<AuthProfile?> get userChanges =>
      client.auth.onAuthStateChange.map((state) => _profile(state.session));

  @override
  Future<AuthProfile?> restoreSession() async => _profile(
    await client.auth.getSession().timeout(const Duration(seconds: 15)),
  );

  @override
  Future<bool> signInWithGoogle() => client.auth.signInWithOAuth(
    OAuthProvider.google,
    redirectTo: AppConfig.authRedirect,
    authScreenLaunchMode: LaunchMode.externalApplication,
  );

  @override
  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);
}
