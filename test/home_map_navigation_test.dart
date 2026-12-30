import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/app/theme/app_theme.dart';
import 'package:safealert/features/auth/application/auth_controller.dart';
import 'package:safealert/features/auth/application/auth_scope.dart';
import 'package:safealert/features/home/presentation/home_screen.dart';
import 'package:safealert/features/incidents/presentation/incidents_screen.dart';
import 'package:safealert/features/incidents/presentation/widgets/incident_map_canvas.dart';

import 'incident_map_canvas_test.dart' show LocalTestTiles, settleMap;
import 'fake_auth_repository.dart';
import 'fake_incident_map_services.dart';
import 'fake_incident_reader.dart';
import 'incidents_map_screen_test.dart' show MapHarness;

Finder keyed(String key) => find.byKey(ValueKey(key));

Future<void> mountHome(
  WidgetTester tester,
  FakeIncidentMapServices services,
  FakeIncidentReader reader,
  MapHarness map, {
  IncidentMapBuilder? mapBuilder,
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
        home: HomeScreen(
          mapServices: services,
          reader: reader,
          mapBuilder:
              mapBuilder ??
              (context, data) => SizedBox.expand(
                key: const ValueKey('home_map_surface'),
                child: map.build(context, data),
              ),
        ),
      ),
    ),
  );
  if (mapBuilder != null) {
    await settleMap(tester);
  } else {
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'Mapa inicial ocupa la mayoría y conserva filtros al cambiar pestaña',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      final services = FakeIncidentMapServices()
        ..records = [
          mapIncident(),
          mapIncident(id: 'resolved', status: 'RESUELTA', latitude: -12.06),
        ];
      final map = MapHarness();
      final reader = FakeIncidentReader();
      await mountHome(tester, services, reader, map);
      expect(
        tester.getSize(keyed('home_map_surface')).height,
        greaterThan(844 * .65),
      );
      expect(map.data.location, isNotNull);
      expect(
        tester
            .getSemantics(keyed('nav_incidents'))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(map.data.groups, hasLength(2));
      final mapState = tester.state(find.byType(IncidentsScreen));
      await tester.tap(keyed('map_filter_active'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('nav_myAlerts'));
      await tester.pumpAndSettle();
      expect(keyed('screen_myAlerts'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(keyed('screen_incidents'), findsOneWidget);
      expect(tester.state(find.byType(IncidentsScreen)), same(mapState));
      expect(map.data.groups, hasLength(1));
      expect(services.listCalls, 1);
      expect(services.locationCalls, 1);
      semantics.dispose();
    },
  );

  testWidgets(
    'Categoría compacta filtra y el formulario actualiza el mapa al volver',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final services = FakeIncidentMapServices()
        ..records = [
          mapIncident(),
          mapIncident(id: 'road', categoryId: 6, latitude: -12.06),
        ];
      final reader = FakeIncidentReader();
      final map = MapHarness();
      await mountHome(tester, services, reader, map);
      await tester.tap(keyed('home_category_filter'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('home_category_5'));
      await tester.pumpAndSettle();
      expect(map.data.groups.single.incidents.single.id, 'map-1');
      await tester.tap(keyed('nav_myAlerts'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('empty_report_incident'));
      await tester.pumpAndSettle();
      expect(keyed('screen_reportIncident'), findsOneWidget);
      services.records = [mapIncident(id: 'new')];
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(keyed('screen_myAlerts'), findsOneWidget);
      expect(reader.listCalls, 2);
      await tester.tap(keyed('nav_incidents'));
      await tester.pumpAndSettle();
      expect(map.data.groups.single.incidents.single.id, 'new');
      expect(services.listCalls, 2);
      expect(services.locationCalls, 1);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Errores simultáneos no ocultan reintentos con texto al 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final services = FakeIncidentMapServices()
      ..records = [mapIncident(categoryId: 6)]
      ..failLocation = true;
    final tiles = LocalTestTiles()..fail = true;
    await mountHome(
      tester,
      services,
      FakeIncidentReader(),
      MapHarness(),
      mapBuilder: (context, data) =>
          IncidentMapCanvas(data: data, tileProvider: tiles),
    );
    expect(find.byIcon(Icons.location_off_outlined), findsOneWidget);
    await tester.tap(keyed('center_map_location'));
    await tester.pumpAndSettle();
    expect(find.text('Permiso de ubicación denegado.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.ensureVisible(keyed('home_category_filter'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('home_category_filter'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(keyed('home_category_6'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('home_category_6'));
    await tester.pumpAndSettle();
    services.failList = true;
    await tester.ensureVisible(keyed('refresh_incidents_map'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('refresh_incidents_map'));
    await tester.pumpAndSettle();
    expect(keyed('incidents_map_error'), findsOneWidget);
    expect(keyed('map_tiles_error'), findsOneWidget);
    expect(
      tester.getRect(keyed('map_controls_panel')).bottom,
      lessThan(tester.getRect(keyed('map_tiles_notice')).top),
    );
    expect(
      tester.getRect(keyed('center_map_location')).bottom,
      lessThan(tester.getRect(keyed('osm_attribution')).top),
    );
    services.failList = false;
    await tester.ensureVisible(keyed('retry_incidents_map'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('retry_incidents_map'));
    await tester.pumpAndSettle();
    expect(keyed('incidents_map_error'), findsNothing);
    tiles.fail = false;
    await tester.ensureVisible(keyed('retry_map_tiles'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('retry_map_tiles'));
    await settleMap(tester);
    expect(keyed('map_tiles_error'), findsNothing);
    expect(keyed('osm_attribution').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
