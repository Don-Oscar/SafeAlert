import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:safealert/app/theme/app_theme.dart';
import 'package:safealert/features/incidents/domain/incident_report.dart';
import 'package:safealert/features/incidents/presentation/widgets/incident_map_canvas.dart';

import 'fake_incident_map_services.dart';

Future<void> settleMap(WidgetTester tester) async {
  // Image codecs complete outside the test's fake clock.
  await tester.runAsync(
    () => precacheImage(
      MemoryImage(TileProvider.transparentImage),
      tester.element(find.byType(FlutterMap)),
    ),
  );
  await tester.pumpAndSettle();
}

class LocalTestTiles extends TileProvider {
  bool fail = false;
  int calls = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    calls++;
    return MemoryImage(
      fail ? Uint8List.fromList([0]) : TileProvider.transparentImage,
    );
  }
}

void main() {
  testWidgets(
    'FlutterMap dibuja posición propia, estados y atribución visible',
    (tester) async {
      final tiles = LocalTestTiles();
      IncidentMapGroup? tapped;
      final groups = groupIncidentMarkers([
        mapIncident(),
        mapIncident(id: 'resolved', status: 'RESUELTA', latitude: -12.038),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: IncidentMapCanvas(
              tileProvider: tiles,
              data: IncidentMapViewData(
                groups: groups,
                location: ReportLocation(-12.045, -77.044),
                centerRequest: 0,
                onGroupTap: (group) => tapped = group,
                selectedGroupId: groups.first.id,
              ),
            ),
          ),
        ),
      );
      await settleMap(tester);
      final layer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
      expect(layer.markers, hasLength(3));
      expect(layer.markers.first.point, const LatLng(-12.045, -77.044));
      expect(find.byTooltip('Tu ubicación aproximada'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('selected_marker_map-1')),
        findsOneWidget,
      );
      final pins = tester.widgetList<Icon>(find.byIcon(Icons.location_on));
      expect(
        pins.map((pin) => pin.color),
        containsAll([AppColors.active, AppColors.resolved]),
      );
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('osm_attribution'))).bottom,
        lessThanOrEqualTo(600),
      );
      final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(
        tileLayer.urlTemplate,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      );
      expect(tiles.headers['User-Agent'], contains('com.example.safealert'));
      expect(tileLayer.panBuffer, 0);
      expect(tiles.calls, greaterThan(0));
      await tester.tap(find.byKey(const ValueKey('osm_marker_map-1')));
      expect(tapped!.incidents.single.id, 'map-1');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Error de mapas conserva atribución y admite reintento', (
    tester,
  ) async {
    final tiles = LocalTestTiles()..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IncidentMapCanvas(
            tileProvider: tiles,
            data: IncidentMapViewData(
              groups: const [],
              location: null,
              centerRequest: 0,
              onGroupTap: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('map_tiles_loading')), findsOneWidget);
    await settleMap(tester);
    expect(find.byKey(const ValueKey('map_tiles_error')), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    tiles.fail = false;
    await tester.tap(find.byKey(const ValueKey('retry_map_tiles')));
    await settleMap(tester);
    expect(find.byKey(const ValueKey('map_tiles_error')), findsNothing);
    expect(find.byKey(const ValueKey('map_tiles_loading')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Filtros conservan cámara y centrar responde a la solicitud', (
    tester,
  ) async {
    final tiles = LocalTestTiles();
    final groups = groupIncidentMarkers([mapIncident()]);
    var request = 0;
    var showGroups = true;
    Widget view() => MaterialApp(
      home: Scaffold(
        body: IncidentMapCanvas(
          tileProvider: tiles,
          data: IncidentMapViewData(
            groups: showGroups ? groups : [],
            location: ReportLocation(-12.045, -77.044),
            centerRequest: request,
            onGroupTap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(view());
    await settleMap(tester);
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    map.move(const LatLng(-12.1, -77.1), 12);
    showGroups = false;
    await tester.pumpWidget(view());
    await settleMap(tester);
    expect(map.camera.center, const LatLng(-12.1, -77.1));
    request++;
    await tester.pumpWidget(view());
    await settleMap(tester);
    expect(map.camera.center, const LatLng(-12.045, -77.044));
    expect(tester.takeException(), isNull);
  });
}
