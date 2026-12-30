import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/features/incidents/application/my_alerts_controller.dart';
import 'package:safealert/features/incidents/domain/incident_record.dart';

void main() {
  late _PendingReader reader;
  late MyAlertsController controller;
  var disposed = false;

  setUp(() {
    reader = _PendingReader();
    controller = MyAlertsController(reader);
    disposed = false;
  });
  tearDown(() {
    if (!disposed) {
      controller.dispose();
    }
  });

  Future<void> initialPage(List<IncidentRecord> rows) async {
    controller.setUser('owner-a');
    reader.calls.single.result.complete(rows);
    await _settle();
  }

  test('Sin sesión no consulta ni conserva alertas', () async {
    await controller.refresh();
    await controller.loadMore();
    expect(reader.calls, isEmpty);
    expect(controller.items, isEmpty);
    expect(controller.loading, isFalse);
  });

  test(
    'Carga con propietario y descarta filas ajenas en la respuesta',
    () async {
      controller.setUser('owner-a');
      expect(controller.loading, isTrue);
      expect(reader.calls.single.userId, 'owner-a');
      expect(reader.calls.single.offset, 0);
      expect(reader.calls.single.limit, MyAlertsController.pageSize);
      reader.calls.single.result.complete([
        _record('mine'),
        _record('foreign', owner: 'owner-b'),
      ]);
      await _settle();
      expect(controller.items.map((item) => item.id), ['mine']);
      expect(controller.loading, isFalse);
      expect(controller.hasMore, isFalse);
      expect(controller.error, isNull);
    },
  );

  test('Error inicial admite reintento hasta un resultado vacío', () async {
    controller.setUser('owner-a');
    reader.calls.single.result.completeError(Exception('Sin conexión'));
    await _settle();
    expect(controller.loading, isFalse);
    expect(controller.error, isNotNull);
    expect(controller.items, isEmpty);

    final retry = controller.refresh();
    reader.calls.last.result.complete([]);
    await retry;
    expect(controller.error, isNull);
    expect(controller.items, isEmpty);
    expect(controller.hasMore, isFalse);
  });

  test('Paginación evita duplicados y llamadas simultáneas', () async {
    await initialPage(List.generate(20, (index) => _record('row-$index')));
    expect(controller.hasMore, isTrue);
    final nextPage = controller.loadMore();
    await controller.loadMore();
    expect(reader.calls, hasLength(2));
    expect(reader.calls.last.offset, 20);
    expect(controller.loadingMore, isTrue);
    reader.calls.last.result.complete([_record('row-19'), _record('row-20')]);
    await nextPage;
    expect(controller.items, hasLength(21));
    expect(controller.items.map((item) => item.id).toSet(), hasLength(21));
    expect(controller.hasMore, isFalse);
    expect(controller.loadingMore, isFalse);
    await controller.loadMore();
    expect(reader.calls, hasLength(2));
  });

  test('Error al ampliar conserva filas y reintenta la misma página', () async {
    await initialPage(List.generate(20, (index) => _record('row-$index')));
    final failed = controller.loadMore();
    reader.calls.last.result.completeError(Exception('Sin conexión'));
    await failed;
    expect(controller.items, hasLength(20));
    expect(controller.hasMore, isTrue);
    expect(controller.error, isNotNull);
    expect(controller.loadingMore, isFalse);

    final retried = controller.loadMore();
    expect(reader.calls.last.offset, 20);
    reader.calls.last.result.complete([_record('row-20')]);
    await retried;
    expect(controller.error, isNull);
    expect(controller.items, hasLength(21));
  });

  test(
    'Error al actualizar conserva contenido y luego permite reemplazarlo',
    () async {
      await initialPage([_record('old')]);
      final failed = controller.refresh();
      reader.calls.last.result.completeError(Exception('Sin conexión'));
      await failed;
      expect(controller.items.single.id, 'old');
      expect(controller.error, isNotNull);

      final retried = controller.refresh();
      reader.calls.last.result.complete([_record('new', status: 'RESUELTA')]);
      await retried;
      expect(controller.items.single.id, 'new');
      expect(controller.items.single.isResolved, isTrue);
      expect(controller.error, isNull);
    },
  );

  test(
    'Cambio de cuenta elimina contenido y descarta respuesta anterior',
    () async {
      controller.setUser('owner-a');
      final oldRequest = reader.calls.single;
      controller.setUser('owner-b');
      expect(controller.userId, 'owner-b');
      expect(controller.items, isEmpty);
      expect(reader.calls.last.userId, 'owner-b');
      reader.calls.last.result.complete([
        _record('new-owner', owner: 'owner-b'),
      ]);
      await _settle();
      oldRequest.result.complete([_record('old-owner')]);
      await _settle();
      expect(controller.items.single.id, 'new-owner');
      expect(controller.loading, isFalse);
      expect(controller.error, isNull);
    },
  );

  test(
    'Cerrar sesión durante carga ignora tanto resultados como errores',
    () async {
      await initialPage(List.generate(20, (index) => _record('row-$index')));
      final pending = controller.loadMore();
      controller.setUser(null);
      expect(controller.items, isEmpty);
      expect(controller.userId, isNull);
      expect(controller.loading, isFalse);
      expect(controller.loadingMore, isFalse);
      reader.calls.last.result.completeError(Exception('Respuesta tardía'));
      await pending;
      expect(controller.items, isEmpty);
      expect(controller.error, isNull);
    },
  );

  test(
    'Actualizar descarta una página pendiente de la lista anterior',
    () async {
      await initialPage(List.generate(20, (index) => _record('row-$index')));
      final oldPage = controller.loadMore();
      final oldRequest = reader.calls.last;
      final refreshed = controller.refresh();
      expect(reader.calls.last.offset, 0);
      reader.calls.last.result.complete([_record('fresh')]);
      await refreshed;
      oldRequest.result.complete([_record('outdated')]);
      await oldPage;
      expect(controller.items.map((item) => item.id), ['fresh']);
      expect(controller.loadingMore, isFalse);
    },
  );

  test(
    'Liberar controlador durante una consulta no notifica después',
    () async {
      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.setUser('owner-a');
      final beforeDispose = notifications;
      controller.dispose();
      disposed = true;
      reader.calls.single.result.complete([_record('late')]);
      await _settle();
      expect(notifications, beforeDispose);
    },
  );
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

IncidentRecord _record(
  String id, {
  String owner = 'owner-a',
  String status = 'ACTIVA',
}) => IncidentRecord(
  id: id,
  userId: owner,
  category: 'Fuga de agua',
  description: 'Una tubería rota junto al parque.',
  status: status,
  createdAt: DateTime.utc(2026, 10, 10, 15),
  latitude: -12.046,
  longitude: -77.043,
);

class _PageCall {
  _PageCall(this.userId, this.offset, this.limit);
  final String userId;
  final int offset;
  final int limit;
  final result = Completer<List<IncidentRecord>>();
}

class _PendingReader implements IncidentReader {
  final calls = <_PageCall>[];

  @override
  Future<List<IncidentRecord>> loadMine({
    required String userId,
    required int offset,
    required int limit,
  }) {
    final call = _PageCall(userId, offset, limit);
    calls.add(call);
    return call.result.future;
  }

  @override
  Future<IncidentRecord?> loadDetail({
    required String userId,
    required String incidentId,
  }) => throw UnimplementedError();

  @override
  Future<Uint8List> loadPhoto({required String userId, required String path}) =>
      throw UnimplementedError();
}
