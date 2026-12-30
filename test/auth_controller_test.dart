import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/app/config/app_config.dart';
import 'package:safealert/features/auth/application/auth_controller.dart';
import 'fake_auth_repository.dart';

void main() {
  late FakeAuthRepository repository;
  late AuthController auth;
  setUp(() {
    repository = FakeAuthRepository();
    auth = AuthController(
      createRepository: () async => repository,
      configured: true,
    );
  });
  tearDown(() async {
    auth.dispose();
    await repository.changes.close();
  });

  test('restores own session and handles expiration', () async {
    repository.restored = testProfile;
    await auth.start();
    expect(auth.user?.id, testProfile.id);
    repository.changes.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(auth.user, isNull);
  });
  test('restoration failure can be retried', () async {
    repository.failRestore = true;
    await auth.start();
    expect(auth.phase, AuthPhase.failed);
    repository.failRestore = false;
    repository.restored = testProfile;
    await auth.start();
    expect(auth.phase, AuthPhase.ready);
    expect(auth.user, testProfile);
  });
  test('duplicate login taps and cancellation retry', () async {
    await auth.start();
    repository.pendingLogin = Completer<bool>();
    final pending = auth.signIn();
    await auth.signIn();
    expect(repository.loginCalls, 1);
    repository.pendingLogin!.complete(true);
    await pending;
    expect(auth.awaitingGoogle, isTrue);
    await auth.signIn();
    expect(repository.loginCalls, 1);
    auth.retryGoogle();
    repository.pendingLogin = null;
    await auth.signIn();
    expect(repository.loginCalls, 2);
    repository.changes.add(testProfile);
    await Future<void>.delayed(Duration.zero);
    expect(auth.user, testProfile);
    expect(auth.awaitingGoogle, isFalse);
  });
  test('login failure is recoverable', () async {
    await auth.start();
    repository.failLogin = true;
    await auth.signIn();
    expect(auth.busy, isFalse);
    expect(auth.message, contains('No pudimos abrir Google'));
    repository.failLogin = false;
    await auth.signIn();
    expect(auth.awaitingGoogle, isTrue);
  });
  test('auth stream error is handled with retry', () async {
    await auth.start();
    repository.changes.addError(StateError('Token refresh failed'));
    await Future<void>.delayed(Duration.zero);
    expect(auth.phase, AuthPhase.failed);
    expect(auth.user, isNull);
    await auth.start();
    expect(auth.phase, AuthPhase.ready);
  });
  test(
    'signout failure retains profile when repository retains session',
    () async {
      repository.restored = testProfile;
      await auth.start();
      repository.failSignOut = true;
      await auth.signOut();
      expect(auth.user, testProfile);
      expect(auth.message, isNotNull);
      repository.failSignOut = false;
      await auth.signOut();
      expect(auth.user, isNull);
    },
  );
  test('configuration rejects secrets and insecure URLs', () {
    const url = 'https://project.supabase.co';
    expect(
      const AppConfig(url: url, publicKey: 'sb_publishable_example').isValid,
      isTrue,
    );
    expect(
      const AppConfig(url: url, publicKey: 'sb_secret_example').isValid,
      isFalse,
    );
    expect(
      const AppConfig(
        url: 'http://project.supabase.co',
        publicKey: 'sb_publishable_example',
      ).isValid,
      isFalse,
    );
    for (final role in ['anon', 'service_role']) {
      final payload = base64Url.encode(utf8.encode(jsonEncode({'role': role})));
      expect(
        AppConfig(url: url, publicKey: 'header.$payload.signature').isValid,
        role == 'anon',
      );
    }
  });
}
