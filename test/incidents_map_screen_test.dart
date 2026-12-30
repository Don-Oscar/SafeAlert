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
import 'package:safealert/features/incidents/presentation/incidents_screen.dart';
import 'package:safealert/features/incidents/presentation/widgets/incident_map_canvas.dart';
import 'package:safealert/features/incidents/presentation/widgets/incident_marker_sheet.dart';

import 'fake_auth_repository.dart';
import 'fake_incident_map_services.dart';
import 'fake_incident_reader.dart';

Finder keyed(String key) => find.byKey(ValueKey(key));

// Isolates the map surface; filtering, sheets and navigation use production
// widgets. FlutterMap is verified separately with local tile images.
class MapHarness {
  late IncidentMapViewData data;

  Widget build(BuildContext context, IncidentMapViewData value) {
    data = value;
    return Align(
      alignment: Alignment.center,
      child: Wrap(
        children: [
          for (final group in data.groups)
            IconButton(
              key: ValueKey('marker_${group.incidents.first.id}'),
              onPressed: () => data.onGroupTap(group),
              icon: const Icon(Icons.location_on),
            ),
        ],
      ),
    );
  }
}

Future<FakeAuthRepository> showMap(
  WidgetTester tester,
  FakeIncidentMapServices services,
  MapHarness map, {
  FakeIncidentReader? reader,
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
        home: IncidentsScreen(
          services: services,
          detailReader: reader,
          mapBuilder: map.build,
        ),
      ),
    ),
  );
  return repository;
}

Future<void> selectCategory(WidgetTester tester, String name) async {
  await tester.tap(find.byType(DropdownButtonFormField<int>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Carga independiente del GPS y vacío sobre el mapa', (
    tester,
  ) async {
    final pending = Completer<List<IncidentRecord>>();
    final services = FakeIncidentMapServices()..pending = pending;
    final map = MapHarness();
    await showMap(tester, services, map);
    expect(keyed('incidents_map_loading'), findsOneWidget);
    await tester.pump();
    expect(map.data.location, isNotNull);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(keyed('incidents_map_loading'), findsNothing);
    expect(find.text('Todavía no hay incidentes publicados.'), findsOneWidget);
    expect(services.users, ['user-1']);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets(
    'Filtros de estado y categoría se combinan sin nuevas consultas',
    (tester) async {
      final services = FakeIncidentMapServices()
        ..records = [
          mapIncident(),
          mapIncident(
            id: 'resolved-water',
            status: 'RESUELTA',
            latitude: -12.05,
          ),
          mapIncident(
            id: 'resolved-road',
            status: 'RESUELTA',
            categoryId: 6,
            category: 'Riesgo en vía pública o infraestructura',
            latitude: -12.06,
          ),
        ];
      final map = MapHarness();
      await showMap(tester, services, map);
      await tester.pumpAndSettle();
      expect(map.data.groups, hasLength(3));
      await tester.tap(keyed('map_filter_resolved'));
      await tester.pumpAndSettle();
      expect(map.data.groups, hasLength(2));
      expect(map.data.groups.every((group) => !group.hasActive), isTrue);
      await selectCategory(tester, 'Fuga de agua');
      expect(map.data.groups.single.incidents.single.id, 'resolved-water');
      await tester.tap(keyed('map_filter_active'));
      await tester.pumpAndSettle();
      expect(map.data.groups.single.incidents.single.id, 'map-1');
      await selectCategory(tester, 'Riesgo en vía pública o infraestructura');
      expect(map.data.groups, isEmpty);
      expect(find.text('No hay incidentes con estos filtros.'), findsOneWidget);
      await tester.tap(keyed('map_filter_all'));
      await tester.pumpAndSettle();
      expect(map.data.groups.single.incidents.single.id, 'resolved-road');
      await selectCategory(tester, 'Todas las categorías');
      expect(map.data.groups, hasLength(3));
      expect(services.listCalls, 1);
      await tester.tap(keyed('map_filter_active'));
      await selectCategory(tester, 'Riesgo en vía pública o infraestructura');
      await tester.tap(keyed('clear_map_filters'));
      await tester.pumpAndSettle();
      expect(map.data.groups, hasLength(3));
      expect(keyed('map_category_null'), findsOneWidget);
      expect(services.listCalls, 1);
    },
  );

  testWidgets(
    'Marcador abre ficha y detalle compartido con foto sin autor privado',
    (tester) async {
      final incident = mapIncident(photo: 'another-owner/public-incident.jpg');
      final services = FakeIncidentMapServices()..records = [incident];
      final reader = FakeIncidentReader()
        ..shared = true
        ..records = [incident];
      final map = MapHarness();
      await showMap(tester, services, map, reader: reader);
      await tester.pumpAndSettle();
      await tester.tap(keyed('marker_map-1'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: keyed('incident_marker_sheet'),
          matching: find.text('Activa'),
        ),
        findsOneWidget,
      );
      expect(find.text('Hace 8 min'), findsOneWidget);
      expect(keyed('map_sheet_distance'), findsOneWidget);
      expect(keyed('map_sheet_location'), findsOneWidget);
      expect(keyed('map_sheet_description'), findsOneWidget);
      expect(map.data.selectedGroupId, map.data.groups.single.id);
      expect(find.text('Distancia en línea recta.'), findsOneWidget);
      expect(find.text(testProfile.email!), findsNothing);
      await tester.tap(keyed('open_map_incident'));
      await tester.pumpAndSettle();
      expect(map.data.selectedGroupId, isNull);
      expect(
        tester
            .widget<IncidentDetailScreen>(find.byType(IncidentDetailScreen))
            .shared,
        isTrue,
      );
      expect(find.text(incident.description), findsOneWidget);
      await tester.ensureVisible(keyed('photo_${incident.imagePath}'));
      await tester.pumpAndSettle();
      expect(reader.detailCalls, 1);
      expect(reader.photoCalls, 1);
      expect(reader.owners.every((owner) => owner == 'user-1'), isTrue);
      expect(find.text('another-owner'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(keyed('screen_incidents'), findsOneWidget);
      expect(map.data.groups, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Incidentes superpuestos comparten marcador y se recorren en ficha',
    (tester) async {
      final first = mapIncident();
      final second = mapIncident(
        id: 'second',
        status: 'RESUELTA',
        categoryId: 6,
        category: 'Otro reporte',
      );
      final services = FakeIncidentMapServices()..records = [first, second];
      final reader = FakeIncidentReader()
        ..shared = true
        ..records = [first, second];
      final map = MapHarness();
      await showMap(tester, services, map, reader: reader);
      await tester.pumpAndSettle();
      expect(map.data.groups.single.incidents, hasLength(2));
      expect(map.data.groups.single.hasActive, isTrue);
      await tester.tap(keyed('marker_map-1'));
      await tester.pumpAndSettle();
      expect(find.text('1 de 2 en esta ubicación'), findsOneWidget);
      await tester.tap(keyed('next_map_incident'));
      await tester.pumpAndSettle();
      expect(find.text('2 de 2 en esta ubicación'), findsOneWidget);
      expect(
        find.descendant(
          of: keyed('incident_marker_sheet'),
          matching: find.text('Resuelta'),
        ),
        findsOneWidget,
      );
      await tester.tap(keyed('open_map_incident'));
      await tester.pumpAndSettle();
      expect(find.text(second.description), findsOneWidget);
    },
  );

  testWidgets('Error recuperable conserva marcadores durante actualización', (
    tester,
  ) async {
    final services = FakeIncidentMapServices()
      ..records = [mapIncident()]
      ..failList = true;
    final map = MapHarness();
    await showMap(tester, services, map);
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión de prueba.'), findsOneWidget);
    services.failList = false;
    await tester.tap(keyed('retry_incidents_map'));
    await tester.pumpAndSettle();
    expect(map.data.groups, hasLength(1));
    services.failList = true;
    await tester.tap(keyed('refresh_incidents_map'));
    await tester.pumpAndSettle();
    expect(map.data.groups, hasLength(1));
    expect(keyed('incidents_map_error'), findsOneWidget);
    expect(services.listCalls, 3);
  });

  testWidgets('GPS denegado permite consultar, abrir ajustes y reintentar', (
    tester,
  ) async {
    final services = FakeIncidentMapServices()
      ..records = [mapIncident()]
      ..failLocation = true;
    final map = MapHarness();
    await showMap(tester, services, map);
    await tester.pumpAndSettle();
    await tester.tap(keyed('marker_map-1'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(keyed('map_sheet_distance')).data,
      'Ubicación no disponible',
    );
    Navigator.of(tester.element(keyed('incident_marker_sheet'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(keyed('map_location_unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Permiso de ubicación denegado.'), findsOneWidget);
    await tester.tap(keyed('map_location_settings'));
    await tester.pumpAndSettle();
    expect(services.settingsCalls, 1);
    services.failLocation = false;
    await tester.tap(keyed('center_map_location'));
    await tester.pumpAndSettle();
    await tester.tap(keyed('retry_map_location'));
    await tester.pumpAndSettle();
    expect(map.data.location, isNotNull);
    expect(services.locationCalls, 2);
    expect(keyed('map_location_unavailable'), findsNothing);
    final request = map.data.centerRequest;
    await tester.tap(keyed('center_map_location'));
    await tester.pumpAndSettle();
    expect(map.data.centerRequest, request + 1);
    expect(services.locationCalls, 2);
  });

  testWidgets('GPS apagado muestra instrucciones y abre ajustes de ubicación', (
    tester,
  ) async {
    final services = FakeIncidentMapServices()
      ..gpsDisabled = true
      ..records = [mapIncident()];
    final map = MapHarness();
    await showMap(tester, services, map);
    await tester.pumpAndSettle();
    expect(map.data.groups, hasLength(1));
    await tester.tap(keyed('map_location_unavailable'));
    await tester.pumpAndSettle();
    expect(
      find.text('Activa la ubicación del teléfono y vuelve a intentarlo.'),
      findsOneWidget,
    );
    await tester.tap(keyed('map_gps_settings'));
    await tester.pumpAndSettle();
    expect(services.gpsSettingsCalls, 1);
    expect(services.settingsCalls, 0);
  });

  testWidgets(
    'Cambio de cuenta descarta mapa anterior y bloquea la ficha abierta',
    (tester) async {
      final services = FakeIncidentMapServices()..records = [mapIncident()];
      final map = MapHarness();
      final repository = await showMap(tester, services, map);
      await tester.pumpAndSettle();
      await tester.tap(keyed('marker_map-1'));
      await tester.pumpAndSettle();
      expect(keyed('osm_attribution').hitTestable(), findsOneWidget);
      services.records = [];
      repository.changes.add(
        const AuthProfile(id: 'user-2', name: 'Segunda cuenta'),
      );
      await tester.pumpAndSettle();
      expect(keyed('open_map_incident'), findsNothing);
      expect(
        find.text('Tu sesión cambió. Vuelve a abrir el mapa.'),
        findsOneWidget,
      );
      expect(map.data.groups, isEmpty);
      expect(services.users.last, 'user-2');
    },
  );

  testWidgets('Mapa y ficha admiten 320px, texto al 200% y categoría larga', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const category = 'Riesgo en vía pública o infraestructura';
    final services = FakeIncidentMapServices()
      ..records = [mapIncident(categoryId: 6, category: category)]
      ..failLocation = true;
    await showMap(tester, services, MapHarness());
    await tester.pumpAndSettle();
    await selectCategory(tester, category);
    expect(tester.takeException(), isNull);
    await tester.tap(keyed('marker_map-1'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(keyed('open_map_incident'));
    await tester.pumpAndSettle();
    expect(keyed('osm_attribution').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(Card), findsNothing);
  });

  test('Tiempo relativo y distancia son aproximados y legibles', () {
    final now = DateTime.utc(2026, 10, 14, 15);
    expect(
      incidentRelativeTime(now.add(const Duration(minutes: 1)), now: now),
      'Hace un momento',
    );
    expect(
      incidentRelativeTime(now.subtract(const Duration(days: 1)), now: now),
      'Hace 1 día',
    );
    expect(
      incidentRelativeTime(now.subtract(const Duration(days: 3)), now: now),
      'Hace 3 días',
    );
    expect(incidentApproximateDistance(null), 'Ubicación no disponible');
    expect(incidentApproximateDistance(24), 'A menos de 100 m aprox.');
    expect(incidentApproximateDistance(210), 'A 200 m aprox.');
    expect(incidentApproximateDistance(1523), 'A 1,5 km aprox.');
  });
}
