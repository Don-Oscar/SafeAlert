import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/features/incidents/data/supabase_incident_map_services.dart';
import 'package:safealert/features/incidents/domain/incident_record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _viewer = 'b6000000-0000-4000-8000-000000000001';
const _otherViewer = 'b6000000-0000-4000-8000-000000000002';
const _incident = '60000000-0000-4000-8000-000000000001';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseIncidentMapServices services;
  late List<_CapturedRequest> requests;
  late Object response;
  var statusCode = HttpStatus.ok;
  Completer<void>? requestReceived;
  Completer<void>? releaseResponse;

  setUp(() async {
    requests = [];
    response = <Object>[];
    statusCode = HttpStatus.ok;
    requestReceived = null;
    releaseResponse = null;
    // Servidor local aislado: sin credenciales, registros ni URLs de producción.
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(
        _CapturedRequest(
          request.uri,
          request.method,
          request.headers.value(HttpHeaders.authorizationHeader),
        ),
      );
      requestReceived?.complete();
      if (releaseResponse != null) {
        await releaseResponse!.future;
      }
      request.response.statusCode = statusCode;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'sb_publishable_local_test_only',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    services = SupabaseIncidentMapServices(client: client);
  });

  tearDown(() async {
    if (releaseResponse != null && !releaseResponse!.isCompleted) {
      releaseResponse!.complete();
    }
    await client.dispose();
    await server.close(force: true);
  });

  test('Consulta pública paginada no selecciona ni filtra al autor', () async {
    final token = await _signIn(client, _viewer);
    response = [_row()];
    final records = await services.loadPage(
      userId: _viewer,
      offset: 1000,
      limit: 200,
    );
    final request = requests.single;
    expect(request.method, 'GET');
    expect(request.uri.path, '/rest/v1/incidents');
    expect(request.uri.queryParameters['user_id'], isNull);
    expect(request.uri.queryParameters['offset'], '1000');
    expect(request.uri.queryParameters['limit'], '200');
    expect(
      request.uri.queryParameters['order']!
          .split(',')
          .map((clause) => clause.split('.').take(2).join('.')),
      ['created_at.desc', 'id.desc'],
    );
    expect(
      request.uri.queryParameters['select'],
      'id,category_id,description,status,created_at,resolved_at,image_url,'
      'latitude,longitude,approximate_address,category:categories(name)',
    );
    expect(request.authorization, 'Bearer $token');
    final record = records.single;
    expect(record.id, _incident);
    expect(record.userId, isEmpty);
    expect(record.categoryId, 5);
    expect(record.category, 'Fuga de agua');
    expect(record.latitude, -12.046);
    expect(record.longitude, -77.043);
    expect(record.createdAt, DateTime.utc(2026, 10, 14, 15));
  });

  test(
    'Parser compartido ignora autor extra y preserva datos del incidente',
    () {
      final data = _row()
        ..['user_id'] = _otherViewer
        ..['status'] = 'RESUELTA'
        ..['resolved_at'] = '2026-10-14T16:00:00Z';
      final public = IncidentRecord.fromPublicJson(data);
      expect(public.userId, isEmpty);
      expect(public.categoryId, 5);
      expect(public.isResolved, isTrue);
      expect(public.resolvedAt, DateTime.utc(2026, 10, 14, 16));
      expect(public.approximateAddress, 'Cerca del parque');
      final own = IncidentRecord.fromJson(data);
      expect(own.userId, _otherViewer);
      expect(own.categoryId, 5);
    },
  );

  test('Catálogo consulta solo IDs y nombres con sesión', () async {
    final token = await _signIn(client, _viewer);
    response = [
      {'id': 2, 'name': 'Incendio'},
      {'id': 5, 'name': 'Fuga de agua'},
    ];
    final categories = await services.loadCategories(userId: _viewer);
    expect(categories.map((category) => category.id), [2, 5]);
    expect(categories.map((category) => category.name), [
      'Incendio',
      'Fuga de agua',
    ]);
    expect(requests.single.uri.path, '/rest/v1/categories');
    expect(requests.single.uri.queryParameters['select'], 'id,name');
    expect(requests.single.uri.queryParameters['order'], startsWith('id.asc'));
    expect(requests.single.authorization, 'Bearer $token');
  });

  test(
    'Sin sesión rechaza incidentes y categorías antes de enviar HTTP',
    () async {
      await expectLater(
        services.loadPage(userId: _viewer, offset: 0, limit: 200),
        throwsA(isA<IncidentReadFailure>()),
      );
      await expectLater(
        services.loadCategories(userId: _viewer),
        throwsA(isA<IncidentReadFailure>()),
      );
      expect(requests, isEmpty);
    },
  );

  test(
    'Una cuenta distinta no puede reutilizar la consulta del observador anterior',
    () async {
      await _signIn(client, _otherViewer);
      await expectLater(
        services.loadPage(userId: _viewer, offset: 0, limit: 200),
        throwsA(isA<IncidentReadFailure>()),
      );
      await expectLater(
        services.loadCategories(userId: _viewer),
        throwsA(isA<IncidentReadFailure>()),
      );
      expect(requests, isEmpty);
    },
  );

  test('Página inválida no genera consulta', () async {
    await _signIn(client, _viewer);
    for (final page in [
      (offset: -1, limit: 200),
      (offset: 0, limit: 0),
      (offset: 0, limit: 201),
    ]) {
      await expectLater(
        services.loadPage(
          userId: _viewer,
          offset: page.offset,
          limit: page.limit,
        ),
        throwsArgumentError,
      );
    }
    expect(requests, isEmpty);
  });

  for (final categories in [false, true]) {
    test(
      'Cambio de sesión durante ${categories ? 'catálogo' : 'mapa'} descarta respuesta',
      () async {
        await _signIn(client, _viewer);
        requestReceived = Completer<void>();
        releaseResponse = Completer<void>();
        response = categories
            ? [
                {'id': 5, 'name': 'Fuga de agua'},
              ]
            : [_row()];
        final pending = categories
            ? services.loadCategories(userId: _viewer)
            : services.loadPage(userId: _viewer, offset: 0, limit: 200);
        final rejected = expectLater(
          pending,
          throwsA(isA<IncidentReadFailure>()),
        );
        await requestReceived!.future;
        await _signIn(client, _otherViewer);
        releaseResponse!.complete();
        await rejected;
        expect(requests, hasLength(1));
      },
    );
  }

  test('Error de permisos no se transforma en mapa vacío', () async {
    await _signIn(client, _viewer);
    response = {'code': '42501', 'message': 'permission denied'};
    statusCode = HttpStatus.forbidden;
    await expectLater(
      services.loadPage(userId: _viewer, offset: 0, limit: 200),
      throwsA(isA<PostgrestException>()),
    );
  });
}

Map<String, dynamic> _row() => {
  'id': _incident,
  'category_id': 5,
  'category': {'name': 'Fuga de agua'},
  'description': 'Una tubería rota junto al parque.',
  'status': 'ACTIVA',
  'created_at': '2026-10-14T15:00:00Z',
  'resolved_at': null,
  'image_url': '$_otherViewer/$_incident.jpg',
  'latitude': '-12.046',
  'longitude': -77.043,
  'approximate_address': 'Cerca del parque',
};

Future<String> _signIn(SupabaseClient client, String userId) async {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final expiration =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  final token =
      '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': userId, 'role': 'authenticated', 'exp': expiration})}.'
      'synthetic-local-test-signature';
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': token,
      'token_type': 'bearer',
      'expires_in': 3600,
      'refresh_token': 'synthetic-local-refresh-token',
      'user': {
        'id': userId,
        'aud': 'authenticated',
        'role': 'authenticated',
        'app_metadata': <String, Object>{},
        'user_metadata': <String, Object>{},
        'created_at': '2026-10-14T00:00:00Z',
      },
    }),
  );
  return token;
}

class _CapturedRequest {
  const _CapturedRequest(this.uri, this.method, this.authorization);
  final Uri uri;
  final String method;
  final String? authorization;
}
