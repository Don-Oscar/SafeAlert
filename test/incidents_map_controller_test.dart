import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/features/incidents/application/incidents_map_controller.dart';
import 'package:safealert/features/incidents/domain/incident_map.dart';
import 'package:safealert/features/incidents/domain/incident_record.dart';
import 'package:safealert/features/incidents/domain/incident_report.dart';

void main() {
  late _Services services;
  late IncidentsMapController controller;
  var disposed = false;

  setUp(() {
    services = _Services();
    controller = IncidentsMapController(services);
    disposed = false;
  });
  tearDown(() {
    if (!disposed) {
      controller.dispose();
    }
  });

  Future<void> initial(List<IncidentRecord> records) async {
    controller.setUser('viewer-a');
    services.pages.last.result.complete(records);
    await _settle();
  }

  test('Sin sesión no consulta incidentes ni pide ubicación', () async {
    await controller.refresh();
    await controller.locate();
    expect(services.pages, isEmpty);
    expect(services.positions, isEmpty);
    expect(controller.incidents, isEmpty);
    expect(controller.loading, isFalse);
    expect(controller.locating, isFalse);
  });

  test(
    'Marcadores cargan aunque el GPS siga pendiente o sea rechazado',
    () async {
      controller.setUser('viewer-a');
      expect(controller.loading, isTrue);
      expect(controller.locating, isTrue);
      expect(services.pages.single.userId, 'viewer-a');
      services.pages.single.result.complete([_record('shared')]);
      await _settle();
      expect(controller.incidents.single.id, 'shared');
      expect(controller.categories, hasLength(2));
      expect(controller.loading, isFalse);
      expect(controller.locating, isTrue);
      services.positions.single.completeError(
        const ReportFailure('Sin permiso'),
      );
      await _settle();
      expect(controller.incidents, hasLength(1));
      expect(controller.error, isNull);
      expect(controller.locationError, 'Sin permiso');
      expect(controller.distanceMeters(_record('near')), isNull);
    },
  );

  test('Combina estado y categoría sin hacer nuevas consultas', () async {
    await initial([
      _record('water-active'),
      _record('water-resolved', status: 'RESUELTA'),
      _record('fire-active', category: 2),
      _record('fire-resolved', category: 2, status: 'RESUELTA'),
    ]);
    expect(controller.visibleIncidents, hasLength(4));
    controller.setFilter(IncidentMapFilter.active);
    expect(controller.visibleIncidents.map((item) => item.id), [
      'water-active',
      'fire-active',
    ]);
    controller.setCategory(5);
    expect(controller.visibleIncidents.single.id, 'water-active');
    controller.setFilter(IncidentMapFilter.resolved);
    expect(controller.visibleIncidents.single.id, 'water-resolved');
    controller.setFilter(IncidentMapFilter.all);
    expect(controller.visibleIncidents, hasLength(2));
    controller.setCategory(null);
    expect(controller.visibleIncidents, hasLength(4));
    expect(services.pages, hasLength(1));
  });

  test(
    'Carga más de mil incidentes en páginas de 200 sin truncarlos',
    () async {
      controller.setUser('viewer-a');
      for (var page = 0; page < 6; page++) {
        expect(services.pages.last.offset, page * 200);
        expect(services.pages.last.limit, 200);
        services.pages.last.result.complete(
          List.generate(200, (index) => _record('row-${page * 200 + index}')),
        );
        await _settle();
        expect(controller.loading, isTrue);
      }
      expect(services.pages.last.offset, 1200);
      services.pages.last.result.complete([_record('row-1200')]);
      await _settle();
      expect(controller.incidents, hasLength(1201));
      expect(controller.loading, isFalse);
      expect(services.pages, hasLength(7));
    },
  );

  test('Paginación descarta duplicados y termina con página vacía', () async {
    controller.setUser('viewer-a');
    services.pages.last.result.complete(
      List.generate(200, (index) => _record('row-$index')),
    );
    await _settle();
    services.pages.last.result.complete(
      List.generate(200, (index) => _record('row-${index + 199}')),
    );
    await _settle();
    expect(services.pages.last.offset, 400);
    services.pages.last.result.complete([]);
    await _settle();
    expect(controller.incidents, hasLength(399));
    expect(
      controller.incidents.map((record) => record.id).toSet(),
      hasLength(399),
    );
  });

  test(
    'Fallo de una página conserva lista anterior completa y permite reintentar',
    () async {
      await initial([_record('old')]);
      final refresh = controller.refresh();
      services.pages.last.result.complete(
        List.generate(200, (index) => _record('new-$index')),
      );
      await _settle();
      services.pages.last.result.completeError(Exception('Sin conexión'));
      await refresh;
      expect(controller.incidents.single.id, 'old');
      expect(controller.error, isNotNull);
      expect(controller.loading, isFalse);
      final retry = controller.refresh();
      expect(services.pages.last.offset, 0);
      services.pages.last.result.complete([]);
      await retry;
      expect(controller.incidents, isEmpty);
      expect(controller.error, isNull);
    },
  );

  test('Error de categorías conserva incidentes y puede recuperarse', () async {
    services.failCategories = true;
    await initial([_record('visible')]);
    expect(controller.incidents.single.id, 'visible');
    expect(controller.categories, isEmpty);
    expect(controller.error, contains('categorías'));
    services.failCategories = false;
    final retry = controller.refresh();
    services.pages.last.result.complete([_record('visible')]);
    await retry;
    expect(controller.categories, hasLength(2));
    expect(controller.error, isNull);
  });

  test('Nueva actualización descarta páginas tardías de la anterior', () async {
    controller.setUser('viewer-a');
    final previous = services.pages.single;
    final refresh = controller.refresh();
    services.pages.last.result.complete([_record('fresh')]);
    await refresh;
    previous.result.complete(
      List.generate(200, (index) => _record('stale-$index')),
    );
    await _settle();
    expect(controller.incidents.single.id, 'fresh');
    expect(services.pages, hasLength(2));
    expect(controller.loading, isFalse);
  });

  test(
    'Cambio de cuenta limpia filtros, posición y respuestas pendientes',
    () async {
      controller.setUser('viewer-a');
      final oldPage = services.pages.single;
      final oldPosition = services.positions.single;
      controller.setFilter(IncidentMapFilter.active);
      controller.setCategory(5);
      controller.setUser('viewer-b');
      expect(controller.incidents, isEmpty);
      expect(controller.location, isNull);
      expect(controller.filter, IncidentMapFilter.all);
      expect(controller.categoryId, isNull);
      expect(services.pages.last.userId, 'viewer-b');
      services.pages.last.result.complete([_record('new-viewer')]);
      services.positions.last.complete(ReportLocation(-12, -77));
      await _settle();
      oldPage.result.completeError(Exception('Respuesta tardía'));
      oldPosition.complete(ReportLocation(1, 2));
      await _settle();
      expect(controller.incidents.single.id, 'new-viewer');
      expect(controller.location!.latitude, -12);
      expect(controller.error, isNull);
    },
  );

  test(
    'Cerrar sesión descarta incidentes, categorías y posición pendientes',
    () async {
      services.delayedCategories = Completer<List<IncidentCategory>>();
      controller.setUser('viewer-a');
      controller.setUser(null);
      services.pages.single.result.complete([_record('late')]);
      services.positions.single.complete(ReportLocation(1, 2));
      services.delayedCategories!.complete([const IncidentCategory(5, 'Agua')]);
      await _settle();
      expect(controller.incidents, isEmpty);
      expect(controller.categories, isEmpty);
      expect(controller.location, isNull);
      expect(controller.loading, isFalse);
      expect(controller.locating, isFalse);
      expect(controller.error, isNull);
    },
  );

  test(
    'Ubicación más reciente prevalece y permite distancias aproximadas',
    () async {
      await initial([_record('incident')]);
      final oldLocation = services.positions.single;
      final latestLocation = controller.locate();
      services.positions.last.complete(ReportLocation(-12.046, -77.043));
      await latestLocation;
      oldLocation.complete(ReportLocation(0, 0));
      await _settle();
      expect(controller.distanceMeters(_record('same')), closeTo(0, 0.01));
      expect(
        controller.distanceMeters(_record('north', latitude: -12.036)),
        closeTo(1112, 2),
      );
      expect(
        controller.distanceMeters(_record('bad', latitude: double.nan)),
        isNull,
      );
      expect(controller.location!.latitude, -12.046);
      expect(controller.locating, isFalse);
    },
  );

  test('Fallo de GPS se reintenta sin volver a descargar incidentes', () async {
    await initial([]);
    services.positions.single.completeError(const ReportFailure('Activa GPS'));
    await _settle();
    final retry = controller.locate();
    services.positions.last.complete(ReportLocation(-12.0464, -77.0434));
    await retry;
    expect(controller.location!.latitude, -12.046);
    expect(controller.locationError, isNull);
    expect(services.pages, hasLength(1));
    await controller.openPermissions();
    expect(services.settingsOpened, 1);
  });

  test('Error al abrir ajustes se muestra sin perder marcadores', () async {
    await initial([_record('visible')]);
    services.failSettings = true;
    await controller.openPermissions();
    expect(controller.locationError, contains('Ajustes'));
    expect(controller.incidents.single.id, 'visible');
  });

  test('Dispose invalida todas las respuestas y no notifica', () async {
    var notifications = 0;
    controller.addListener(() => notifications++);
    controller.setUser('viewer-a');
    final before = notifications;
    controller.dispose();
    disposed = true;
    services.pages.single.result.complete([_record('late')]);
    services.positions.single.completeError(Exception('Tarde'));
    await _settle();
    expect(notifications, before);
    expect(services.pages, hasLength(1));
  });
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

IncidentRecord _record(
  String id, {
  int category = 5,
  String status = 'ACTIVA',
  double latitude = -12.046,
}) => IncidentRecord(
  id: id,
  userId: '',
  categoryId: category,
  category: category == 5 ? 'Fuga de agua' : 'Incendio',
  description: 'Incidente compartido.',
  status: status,
  createdAt: DateTime.utc(2026, 10, 14),
  latitude: latitude,
  longitude: -77.043,
);

class _PageCall {
  _PageCall(this.userId, this.offset, this.limit);
  final String userId;
  final int offset;
  final int limit;
  final result = Completer<List<IncidentRecord>>();
}

class _Services implements IncidentMapServices {
  final pages = <_PageCall>[];
  final positions = <Completer<ReportLocation>>[];
  var failCategories = false;
  var failSettings = false;
  var settingsOpened = 0;
  Completer<List<IncidentCategory>>? delayedCategories;

  @override
  Future<List<IncidentCategory>> loadCategories({
    required String userId,
  }) async {
    if (failCategories) throw Exception('Categorías sin conexión');
    if (delayedCategories != null) return delayedCategories!.future;
    return [
      const IncidentCategory(2, 'Incendio'),
      const IncidentCategory(5, 'Fuga de agua'),
    ];
  }

  @override
  Future<List<IncidentRecord>> loadPage({
    required String userId,
    required int offset,
    required int limit,
  }) {
    final call = _PageCall(userId, offset, limit);
    pages.add(call);
    return call.result.future;
  }

  @override
  Future<ReportLocation> locate() {
    final result = Completer<ReportLocation>();
    positions.add(result);
    return result.future;
  }

  @override
  Future<void> openPermissions({bool locationService = false}) async {
    if (failSettings) throw Exception('Ajustes no disponibles');
    settingsOpened++;
  }
}
