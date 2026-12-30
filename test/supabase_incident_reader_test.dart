import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safealert/features/incidents/data/supabase_incident_reader.dart';
import 'package:safealert/features/incidents/domain/incident_record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _owner = 'b5000000-0000-4000-8000-000000000001';
const _otherOwner = 'b5000000-0000-4000-8000-000000000002';
const _incident = '50000000-0000-4000-8000-000000000001';
const _photoPath = '$_owner/$_incident.jpg';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseIncidentReader reader;
  late List<_CapturedRequest> requests;
  late Object response;
  var statusCode = HttpStatus.ok;
  var binary = false;
  Completer<void>? requestReceived;
  Completer<void>? releaseResponse;

  setUp(() async {
    requests = [];
    response = <Object>[];
    statusCode = HttpStatus.ok;
    binary = false;
    requestReceived = null;
    releaseResponse = null;
    // Only loopback is used. No production URL, account or credential is read.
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
      if (binary) {
        request.response.headers.contentType = ContentType('image', 'jpeg');
        request.response.add(response as List<int>);
      } else {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(response));
      }
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'sb_publishable_local_test_only',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    reader = SupabaseIncidentReader(client: client);
  });

  tearDown(() async {
    if (releaseResponse != null && !releaseResponse!.isCompleted) {
      releaseResponse!.complete();
    }
    await client.dispose();
    await server.close(force: true);
  });

  test(
    'Consulta propia usa filtro, orden estable, paginación y sesión',
    () async {
      final token = await _signIn(client, _owner);
      response = [_row()];
      final result = await reader.loadMine(
        userId: _owner,
        offset: 20,
        limit: 20,
      );
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.uri.path, '/rest/v1/incidents');
      expect(request.uri.queryParameters['user_id'], 'eq.$_owner');
      expect(
        request.uri.queryParameters['order']!
            .split(',')
            .map((clause) => clause.split('.').take(2).join('.')),
        ['created_at.desc', 'id.desc'],
      );
      expect(request.uri.queryParameters['offset'], '20');
      expect(request.uri.queryParameters['limit'], '20');
      expect(
        request.uri.queryParameters['select'],
        contains('category:categories(name)'),
      );
      expect(request.authorization, 'Bearer $token');
      final incident = result.single;
      expect(incident.id, _incident);
      expect(incident.category, 'Fuga de agua');
      expect(incident.createdAt, DateTime.utc(2026, 10, 10, 15));
      expect(incident.latitude, -12.046);
      expect(incident.longitude, -77.043);
      expect(incident.imagePath, _photoPath);
      expect(incident.isResolved, isFalse);
    },
  );

  test(
    'Descarta filas de otro autor aunque el servidor las devuelva',
    () async {
      await _signIn(client, _owner);
      response = [_row(), _row(owner: _otherOwner)];
      final result = await reader.loadMine(
        userId: _owner,
        offset: 0,
        limit: 20,
      );
      expect(result, hasLength(1));
      expect(result.single.userId, _owner);
    },
  );

  test(
    'Detalle filtra por ID y autor y acepta incidente inexistente',
    () async {
      await _signIn(client, _owner);
      response = [
        _row()
          ..['status'] = 'RESUELTA'
          ..['resolved_at'] = '2026-10-10T16:00:00Z'
          ..['image_url'] = null,
      ];
      final detail = await reader.loadDetail(
        userId: _owner,
        incidentId: _incident,
      );
      expect(requests.single.uri.queryParameters['id'], 'eq.$_incident');
      expect(requests.single.uri.queryParameters['user_id'], 'eq.$_owner');
      expect(detail!.isResolved, isTrue);
      expect(detail.resolvedAt, DateTime.utc(2026, 10, 10, 16));
      expect(detail.imagePath, isNull);

      response = <Object>[];
      expect(
        await reader.loadDetail(userId: _owner, incidentId: _incident),
        isNull,
      );
    },
  );

  test('Detalle descarta un autor o ID distinto al solicitado', () async {
    await _signIn(client, _owner);
    response = [_row(owner: _otherOwner)];
    expect(
      await reader.loadDetail(userId: _owner, incidentId: _incident),
      isNull,
    );
    response = [_row()..['id'] = '50000000-0000-4000-8000-000000000002'];
    expect(
      await reader.loadDetail(userId: _owner, incidentId: _incident),
      isNull,
    );
  });

  test(
    'Sin sesión rechaza listas, detalle y fotografía antes de consultar',
    () async {
      await expectLater(
        reader.loadMine(userId: _owner, offset: 0, limit: 20),
        throwsA(isA<IncidentReadFailure>()),
      );
      await expectLater(
        reader.loadDetail(userId: _owner, incidentId: _incident),
        throwsA(isA<IncidentReadFailure>()),
      );
      await expectLater(
        reader.loadPhoto(userId: _owner, path: _photoPath),
        throwsA(isA<IncidentReadFailure>()),
      );
      expect(requests, isEmpty);
    },
  );

  test(
    'Una sesión distinta no puede pedir datos en nombre de otro usuario',
    () async {
      await _signIn(client, _otherOwner);
      await expectLater(
        reader.loadMine(userId: _owner, offset: 0, limit: 20),
        throwsA(isA<IncidentReadFailure>()),
      );
      await expectLater(
        reader.loadDetail(userId: _owner, incidentId: _incident),
        throwsA(isA<IncidentReadFailure>()),
      );
      await expectLater(
        reader.loadPhoto(userId: _owner, path: _photoPath),
        throwsA(isA<IncidentReadFailure>()),
      );
      expect(requests, isEmpty);
    },
  );

  test('Rechaza páginas inválidas sin enviar HTTP', () async {
    await _signIn(client, _owner);
    for (final page in [
      (offset: -1, limit: 20),
      (offset: 0, limit: 0),
      (offset: 0, limit: 101),
    ]) {
      await expectLater(
        reader.loadMine(userId: _owner, offset: page.offset, limit: page.limit),
        throwsArgumentError,
      );
    }
    expect(requests, isEmpty);
  });

  test('Descarga bytes desde Storage privado con token de la sesión', () async {
    final token = await _signIn(client, _owner);
    binary = true;
    response = [255, 216, 255, 217];
    final bytes = await reader.loadPhoto(userId: _owner, path: _photoPath);
    expect(bytes, [255, 216, 255, 217]);
    expect(requests.single.method, 'GET');
    expect(
      requests.single.uri.path,
      '/storage/v1/object/incident-images/$_photoPath',
    );
    expect(requests.single.authorization, 'Bearer $token');
    expect(requests.single.uri.queryParameters, isEmpty);
  });

  test(
    'No descarga URLs, rutas ajenas ni recorridos fuera de la carpeta',
    () async {
      await _signIn(client, _owner);
      for (final path in [
        '$_otherOwner/$_incident.jpg',
        'https://example.invalid/photo.jpg',
        '$_owner/../$_incident.jpg',
        '$_owner/not-a-photo.txt',
        '',
      ]) {
        await expectLater(
          reader.loadPhoto(userId: _owner, path: path),
          throwsA(isA<IncidentReadFailure>()),
        );
      }
      expect(requests, isEmpty);
    },
  );

  for (final resource in ['lista', 'detalle', 'foto']) {
    test(
      'Descarta $resource si la sesión cambia durante la descarga',
      () async {
        await _signIn(client, _owner);
        requestReceived = Completer<void>();
        releaseResponse = Completer<void>();
        binary = resource == 'foto';
        response = binary ? [255, 216, 255, 217] : [_row()];
        final Future<Object?> pending = switch (resource) {
          'lista' => reader.loadMine(userId: _owner, offset: 0, limit: 20),
          'detalle' => reader.loadDetail(userId: _owner, incidentId: _incident),
          _ => reader.loadPhoto(userId: _owner, path: _photoPath),
        };
        final rejected = expectLater(
          pending,
          throwsA(isA<IncidentReadFailure>()),
        );
        await requestReceived!.future;
        await _signIn(client, _otherOwner);
        releaseResponse!.complete();
        await rejected;
        expect(requests, hasLength(1));
      },
    );
  }

  test('Error de PostgreSQL no se convierte en lista vacía', () async {
    await _signIn(client, _owner);
    statusCode = HttpStatus.forbidden;
    response = {'code': '42501', 'message': 'permission denied'};
    await expectLater(
      reader.loadMine(userId: _owner, offset: 0, limit: 20),
      throwsA(isA<PostgrestException>()),
    );
  });

  group('Detalle compartido del mapa', () {
    setUp(() {
      reader = SupabaseIncidentReader(client: client, shared: true);
    });

    test('Consulta otro autor sin seleccionar identidad ni perfiles', () async {
      final token = await _signIn(client, _owner);
      response = [_row(owner: _otherOwner)..['category_id'] = 5];
      final detail = await reader.loadDetail(
        userId: _owner,
        incidentId: _incident,
      );
      final query = requests.single.uri.queryParameters;
      expect(query['id'], 'eq.$_incident');
      expect(query.containsKey('user_id'), isFalse);
      expect(query['select'], isNot(contains('user_id')));
      expect(query['select'], isNot(contains('profiles')));
      expect(query['select'], contains('category:categories(name)'));
      expect(requests.single.authorization, 'Bearer $token');
      expect(detail!.userId, isEmpty);
      expect(detail.categoryId, 5);
      expect(detail.description, 'Una tubería rota junto al parque.');
      response = [_row()..['id'] = 'different-id'];
      expect(
        await reader.loadDetail(userId: _owner, incidentId: _incident),
        isNull,
      );
    });

    test(
      'Mis alertas mantiene el filtro del propietario incluso en modo compartido',
      () async {
        await _signIn(client, _owner);
        response = [_row(), _row(owner: _otherOwner)];
        final result = await reader.loadMine(
          userId: _owner,
          offset: 0,
          limit: 20,
        );
        expect(requests.single.uri.queryParameters['user_id'], 'eq.$_owner');
        expect(result.single.userId, _owner);
      },
    );

    test(
      'Foto de otro reporte usa Storage privado y el token del observador',
      () async {
        final token = await _signIn(client, _owner);
        binary = true;
        response = [255, 216, 255, 217];
        const path = '$_otherOwner/$_incident.jpg';
        expect(await reader.loadPhoto(userId: _owner, path: path), response);
        expect(
          requests.single.uri.path,
          '/storage/v1/object/incident-images/$path',
        );
        expect(requests.single.authorization, 'Bearer $token');
        expect(requests.single.uri.queryParameters, isEmpty);
      },
    );

    test(
      'Compartir no permite URLs, recorridos ni carpetas arbitrarias',
      () async {
        await _signIn(client, _owner);
        for (final path in [
          'https://example.invalid/$_incident.jpg',
          '$_otherOwner/../$_incident.jpg',
          'arbitrary/$_incident.jpg',
          '$_otherOwner/photo.jpg',
        ]) {
          await expectLater(
            reader.loadPhoto(userId: _owner, path: path),
            throwsA(isA<IncidentReadFailure>()),
          );
        }
        expect(requests, isEmpty);
      },
    );

    test('La lectura compartida también exige la sesión solicitante', () async {
      await expectLater(
        reader.loadDetail(userId: _owner, incidentId: _incident),
        throwsA(isA<IncidentReadFailure>()),
      );
      await expectLater(
        reader.loadPhoto(userId: _owner, path: _photoPath),
        throwsA(isA<IncidentReadFailure>()),
      );
      expect(requests, isEmpty);
    });

    for (final photo in [false, true]) {
      test(
        'Descarta respuesta compartida ${photo ? 'de foto' : 'de detalle'} al cambiar sesión',
        () async {
          await _signIn(client, _owner);
          requestReceived = Completer<void>();
          releaseResponse = Completer<void>();
          binary = photo;
          response = photo ? [255, 216, 255, 217] : [_row(owner: _otherOwner)];
          final pending = photo
              ? reader.loadPhoto(
                  userId: _owner,
                  path: '$_otherOwner/$_incident.jpg',
                )
              : reader.loadDetail(userId: _owner, incidentId: _incident);
          final rejected = expectLater(
            pending,
            throwsA(isA<IncidentReadFailure>()),
          );
          await requestReceived!.future;
          await _signIn(client, _otherOwner);
          releaseResponse!.complete();
          await rejected;
        },
      );
    }
  });
}

Map<String, dynamic> _row({String owner = _owner}) => {
  'id': _incident,
  'user_id': owner,
  'category': {'name': 'Fuga de agua'},
  'description': 'Una tubería rota junto al parque.',
  'status': 'ACTIVA',
  'created_at': '2026-10-10T15:00:00Z',
  'resolved_at': null,
  'image_url': _photoPath,
  'latitude': '-12.046',
  'longitude': -77.043,
  'approximate_address': null,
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
        'created_at': '2026-10-10T00:00:00Z',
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
