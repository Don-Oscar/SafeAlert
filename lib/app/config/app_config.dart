import 'dart:convert';

class AppConfig {
  const AppConfig({required this.url, required this.publicKey});

  const AppConfig.fromEnvironment()
    : url = const String.fromEnvironment('SUPABASE_URL'),
      publicKey = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  final String url;
  final String publicKey;
  static const authRedirect = 'com.example.safealert://login-callback/';

  bool get isValid {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    if (publicKey.startsWith('sb_publishable_')) {
      return publicKey.length > 'sb_publishable_'.length;
    }
    // Legacy anon keys remain supported; privileged keys never belong in Flutter.
    try {
      final parts = publicKey.split('.');
      if (parts.length != 3) return false;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }
}
