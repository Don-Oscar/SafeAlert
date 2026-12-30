import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/app/theme/app_theme.dart';
import 'package:safealert/features/auth/application/auth_controller.dart';
import 'package:safealert/features/auth/application/auth_scope.dart';
import 'package:safealert/features/auth/domain/auth_repository.dart';
import 'package:safealert/features/incidents/domain/incident_record.dart';
import 'package:safealert/features/incidents/presentation/incident_detail_screen.dart';
import 'package:safealert/features/incidents/presentation/my_alerts_screen.dart';

import 'fake_auth_repository.dart';
import 'fake_incident_reader.dart';

Future<FakeAuthRepository> showAlerts(
  WidgetTester tester,
  FakeIncidentReader reader, {
  Widget? home,
}) async {
  final repository = FakeAuthRepository()..restored = testProfile;
  final auth = AuthController(
    createRepository: () async => repository,
    configured: true,
  );
  await auth.start();
  addTearDown(() async {
    auth.dispose();
    await repository.changes.close();
  });
  await tester.pumpWidget(
    AuthScope(
      controller: auth,
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home ?? MyAlertsScreen(reader: reader),
      ),
    ),
  );
  return repository;
}

Future<void> revealAlert(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      180,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 35,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Muestra carga y luego estado vacío para la cuenta actual', (
    tester,
  ) async {
    final pending = Completer<List<IncidentRecord>>();
    final reader = FakeIncidentReader()..pendingList = pending;
    await showAlerts(tester, reader);
    expect(find.byKey(const ValueKey('my_alerts_loading')), findsOneWidget);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('Todavía no tienes reportes'), findsOneWidget);
    expect(reader.owners, ['user-1']);
    expect(find.byType(Card), findsNothing);
    await tester.tap(find.byKey(const ValueKey('empty_report_incident')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen_reportIncident')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no tienes reportes'), findsOneWidget);
  });

  testWidgets('El error permite reintentar y mostrar reportes propios', (
    tester,
  ) async {
    final reader = FakeIncidentReader()
      ..failList = true
      ..records = [
        testIncident(),
        testIncident(id: 'other', userId: 'user-2', category: 'Otro usuario'),
      ];
    await showAlerts(tester, reader);
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión de prueba.'), findsOneWidget);
    reader.failList = false;
    await tester.tap(find.byKey(const ValueKey('retry_my_alerts')));
    await tester.pumpAndSettle();
    expect(find.text('Fuga de agua'), findsOneWidget);
    expect(find.text('Activa'), findsOneWidget);
    expect(find.text('Otro usuario'), findsNothing);
    expect(find.byKey(const ValueKey('my_alerts_error')), findsNothing);
    expect(reader.listCalls, 2);
  });

  testWidgets('Tocar una alerta abre su detalle completo y permite volver', (
    tester,
  ) async {
    final incident = testIncident(status: 'RESUELTA');
    final reader = FakeIncidentReader()..records = [incident];
    await showAlerts(tester, reader);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fuga de agua'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen_incidentDetail')), findsOneWidget);
    expect(find.text('Resuelta'), findsOneWidget);
    expect(find.textContaining('Resuelto:'), findsOneWidget);
    expect(find.text(incident.description), findsOneWidget);
    await revealAlert(tester, find.text('Latitud: -12.046'));
    expect(find.text('Longitud: -77.043'), findsOneWidget);
    await revealAlert(tester, find.byKey(const ValueKey('incident_detail_id')));
    expect(find.text(incident.id), findsOneWidget);
    expect(reader.detailCalls, 1);
    await tester.tap(find.byTooltip('Actualizar detalle'));
    await tester.pumpAndSettle();
    expect(reader.detailCalls, 2);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen_myAlerts')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Una miniatura fallida permite reintentar sin ocultar el reporte',
    (tester) async {
      final reader = FakeIncidentReader()
        ..records = [testIncident(photo: 'user-1/photo.jpg')]
        ..failPhoto = true;
      await showAlerts(tester, reader);
      await tester.pumpAndSettle();
      expect(find.text('Fuga de agua'), findsOneWidget);
      expect(find.byTooltip('Reintentar foto'), findsOneWidget);
      expect(reader.photoCalls, 1);
      reader.failPhoto = false;
      await tester.tap(find.byTooltip('Reintentar foto'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('photo_user-1/photo.jpg')),
        findsOneWidget,
      );
      expect(reader.photoCalls, 2);
      await tester.pump();
      expect(reader.photoCalls, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Actualizar con error conserva la lista cargada y ofrece reintento',
    (tester) async {
      final reader = FakeIncidentReader()..records = [testIncident()];
      await showAlerts(tester, reader);
      await tester.pumpAndSettle();
      reader.failList = true;
      await tester.tap(find.byKey(const ValueKey('refresh_my_alerts')));
      await tester.pumpAndSettle();
      expect(find.text('Fuga de agua'), findsOneWidget);
      expect(find.text('Sin conexión de prueba.'), findsOneWidget);
      expect(find.byKey(const ValueKey('retry_my_alerts')), findsOneWidget);
    },
  );

  testWidgets(
    'Detalle tiene carga, error recuperable y reporte no disponible',
    (tester) async {
      final pending = Completer<IncidentRecord?>();
      final reader = FakeIncidentReader()..pendingDetail = pending;
      await showAlerts(
        tester,
        reader,
        home: IncidentDetailScreen(incidentId: 'missing', reader: reader),
      );
      expect(
        find.byKey(const ValueKey('incident_detail_loading')),
        findsOneWidget,
      );
      pending.completeError(const IncidentReadFailure('Sin conexión.'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo cargar el incidente'), findsOneWidget);
      reader.pendingDetail = null;
      await tester.tap(find.byKey(const ValueKey('retry_incident_detail')));
      await tester.pumpAndSettle();
      expect(find.text('Incidente no disponible'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Un cambio de cuenta elimina los reportes anteriores', (
    tester,
  ) async {
    final reader = FakeIncidentReader()..records = [testIncident()];
    final repository = await showAlerts(tester, reader);
    await tester.pumpAndSettle();
    expect(find.text('Fuga de agua'), findsOneWidget);
    repository.changes.add(
      const AuthProfile(id: 'user-2', name: 'Segunda cuenta'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fuga de agua'), findsNothing);
    expect(find.text('Todavía no tienes reportes'), findsOneWidget);
    expect(reader.owners.last, 'user-2');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Lista y detalle admiten 320px, texto al 200% y categoría larga',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const category = 'Riesgo en vía pública o infraestructura';
      final reader = FakeIncidentReader()
        ..records = [
          testIncident(category: category, photo: 'user-1/photo.jpg'),
        ]
        ..failPhoto = true;
      await showAlerts(tester, reader);
      await tester.pumpAndSettle();
      await revealAlert(tester, find.text(category));
      expect(find.byType(Card), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(category));
      await tester.pumpAndSettle();
      await revealAlert(
        tester,
        find.byKey(const ValueKey('incident_detail_id')),
      );
      expect(find.text('incident-1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
