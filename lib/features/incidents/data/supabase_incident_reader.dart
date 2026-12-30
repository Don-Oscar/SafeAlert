import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/incident_record.dart';

class SupabaseIncidentReader implements IncidentReader {
  SupabaseIncidentReader({SupabaseClient? client, this.shared = false})
    : _providedClient = client;
  final SupabaseClient? _providedClient;
  final bool shared;
  SupabaseClient get _client => _providedClient ?? Supabase.instance.client;

  static const _columns =
      'id,user_id,description,status,created_at,resolved_at,image_url,'
      'latitude,longitude,approximate_address,category:categories(name)';
  static const _sharedColumns =
      'id,category_id,description,status,created_at,resolved_at,image_url,'
      'latitude,longitude,approximate_address,category:categories(name)';

  void _checkSession(SupabaseClient client, String userId) {
    if (userId.isEmpty || client.auth.currentUser?.id != userId) {
      throw const IncidentReadFailure(
        'Tu sesión cambió. Vuelve a abrir la pantalla desde tu cuenta.',
      );
    }
  }

  @override
  Future<List<IncidentRecord>> loadMine({
    required String userId,
    required int offset,
    required int limit,
  }) async {
    final client = _client;
    _checkSession(client, userId);
    if (offset < 0 || limit < 1 || limit > 100) {
      throw ArgumentError('Página inválida.');
    }
    final rows = await client
        .from('incidents')
        .select(_columns)
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + limit - 1)
        .timeout(const Duration(seconds: 15));
    _checkSession(client, userId);
    return rows
        .map(IncidentRecord.fromJson)
        .where((record) => record.userId == userId)
        .toList(growable: false);
  }

  @override
  Future<IncidentRecord?> loadDetail({
    required String userId,
    required String incidentId,
  }) async {
    final client = _client;
    _checkSession(client, userId);
    var query = client
        .from('incidents')
        .select(shared ? _sharedColumns : _columns)
        .eq('id', incidentId);
    if (!shared) query = query.eq('user_id', userId);
    final row = await query.maybeSingle().timeout(const Duration(seconds: 15));
    _checkSession(client, userId);
    if (row == null) return null;
    final record = shared
        ? IncidentRecord.fromPublicJson(row)
        : IncidentRecord.fromJson(row);
    return (shared || record.userId == userId) && record.id == incidentId
        ? record
        : null;
  }

  @override
  Future<Uint8List> loadPhoto({
    required String userId,
    required String path,
  }) async {
    final client = _client;
    _checkSession(client, userId);
    final parts = path.split('/');
    if (parts.length != 2 ||
        (!shared && parts.first != userId) ||
        (shared &&
            !RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
            ).hasMatch(parts.first)) ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$',
        ).hasMatch(parts.last)) {
      throw const IncidentReadFailure('La fotografía no está disponible.');
    }
    final bytes = await client.storage
        .from('incident-images')
        .download(path)
        .timeout(const Duration(seconds: 20));
    _checkSession(client, userId);
    return bytes;
  }
}
