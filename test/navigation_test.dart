import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/app/safealert_app.dart';
import 'package:safealert/features/auth/application/auth_controller.dart';
import 'fake_auth_repository.dart';

Finder keyed(String value) => find.byKey(ValueKey(value));

Future<void> settleUi(WidgetTester tester) async {
  // The map is now mounted at sign-in. Let cache I/O complete between frames,
  // including tile loads scheduled after the first post-frame callback.
  for (var frame = 0; frame < 30; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    if (frame >= 2 && !tester.binding.hasScheduledFrame) break;
  }
  await tester.pumpAndSettle();
}

Future<void> tapAndSettle(WidgetTester tester, String key) async {
  final target = keyed(key);
  if (target.evaluate().isEmpty) {
    final scrollable = find.byType(Scrollable).last;
    await tester.drag(scrollable, const Offset(0, 4000));
    await settleUi(tester);
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: scrollable,
      maxScrolls: 30,
    );
  }
  await tester.ensureVisible(target);
  await settleUi(tester);
  await tester.tap(target);
  await tester.pump();
  // Finish local cache I/O; external HTTP is still blocked by the test binding.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await settleUi(tester);
  expect(tester.takeException(), isNull);
}

Future<void> enterPrototype(WidgetTester tester) async {
  final repository = FakeAuthRepository()..restored = testProfile;
  final auth = AuthController(
    createRepository: () async => repository,
    configured: true,
  );
  addTearDown(() async {
    auth.dispose();
    await repository.changes.close();
  });
  await auth.start();
  await tester.pumpWidget(SafeAlertApp(auth: auth));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await settleUi(tester);
  expect(keyed('screen_home'), findsOneWidget);
  expect(Navigator.of(tester.element(keyed('screen_home'))).canPop(), isFalse);
}

void main() {
  late Directory cacheDirectory;
  late BuiltInMapCachingProvider cache;
  setUpAll(() async {
    cacheDirectory = await Directory.systemTemp.createTemp(
      'safealert-map-test-',
    );
    cache = BuiltInMapCachingProvider.getOrCreateInstance(
      cacheDirectory: cacheDirectory.path,
    );
    await cache.getTile('https://tile.openstreetmap.org/0/0/0.png');
  });
  tearDownAll(() async {
    await cache.destroy();
    await cacheDirectory.delete(recursive: true);
  });
  testWidgets('Inicio abre sus cuatro destinos y permite volver', (
    tester,
  ) async {
    await enterPrototype(tester);
    for (final destination in [
      'reportIncident',
      'incidents',
      'myAlerts',
      'profile',
    ]) {
      await tapAndSettle(tester, 'nav_$destination');
      expect(keyed('screen_$destination'), findsOneWidget);
      if (destination == 'reportIncident') {
        await tester.tap(find.byType(BackButton));
      } else {
        await tester.binding.handlePopRoute();
      }
      await settleUi(tester);
      expect(keyed('screen_home'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Inicio muestra OpenStreetMap directamente sin clave', (
    tester,
  ) async {
    await enterPrototype(tester);
    await tapAndSettle(tester, 'nav_incidents');
    expect(keyed('screen_incidents'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(keyed('nav_incidentDetail'), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(keyed('screen_home'), findsOneWidget);
  });

  testWidgets('Perfil muestra cuenta propia y cerrar elimina historial', (
    tester,
  ) async {
    await enterPrototype(tester);
    await tapAndSettle(tester, 'nav_profile');
    expect(find.text(testProfile.name), findsOneWidget);
    expect(find.text(testProfile.email!), findsOneWidget);
    expect(keyed('nav_operatorPanel'), findsNothing);
    await tapAndSettle(tester, 'sign_out');
    expect(keyed('screen_login'), findsOneWidget);
    expect(
      Navigator.of(tester.element(keyed('screen_login'))).canPop(),
      isFalse,
    );
    expect(keyed('screen_home'), findsNothing);
    expect(find.text(testProfile.email!), findsNothing);
  });

  testWidgets(
    'Google devuelve sesión y cerrar sesión desde otra ruta limpia pantallas',
    (tester) async {
      final repository = FakeAuthRepository();
      final auth = AuthController(
        createRepository: () async => repository,
        configured: true,
      );
      addTearDown(() async {
        auth.dispose();
        await repository.changes.close();
      });
      await auth.start();
      await tester.pumpWidget(SafeAlertApp(auth: auth));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await settleUi(tester);
      await tapAndSettle(tester, 'sign_in_google');
      expect(keyed('screen_login'), findsOneWidget);
      repository.changes.add(testProfile);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await settleUi(tester);
      expect(keyed('screen_home'), findsOneWidget);
      await tapAndSettle(tester, 'nav_incidents');
      repository.changes.add(null);
      await settleUi(tester);
      expect(keyed('screen_login'), findsOneWidget);
      expect(
        Navigator.of(tester.element(keyed('screen_login'))).canPop(),
        isFalse,
      );
    },
  );
  testWidgets('Todas las pantallas admiten móvil pequeño y texto al 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await enterPrototype(tester);
    for (final destination in ['reportIncident', 'myAlerts']) {
      await tapAndSettle(tester, 'nav_$destination');
      if (destination == 'reportIncident') {
        await tester.tap(find.byType(BackButton));
      } else {
        await tester.binding.handlePopRoute();
      }
      await settleUi(tester);
      expect(tester.takeException(), isNull);
    }
    await tapAndSettle(tester, 'nav_incidents');
    await tapAndSettle(tester, 'nav_profile');
    await tapAndSettle(tester, 'sign_out');
    expect(keyed('screen_login'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
