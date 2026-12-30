import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';

import '../domain/incident_map.dart';
import '../domain/incident_record.dart';
import '../domain/incident_report.dart';
import 'mobile_incident_services.dart';

class SupabaseIncidentMapServices implements IncidentMapServices {
  SupabaseIncidentMapServices({SupabaseClient? client})
    : _providedClient = client;

  final SupabaseClient? _providedClient;
  SupabaseClient get _client => _providedClient ?? Supabase.instance.client;

  static const _columns =
      'id,category_id,description,status,created_at,resolved_at,image_url,'
      'latitude,longitude,approximate_address,category:categories(name)';

  void _checkSession(SupabaseClient client, String userId) {
    if (userId.isEmpty || client.auth.currentUser?.id != userId) {
      throw const IncidentReadFailure(
        'Tu sesión cambió. Vuelve a abrir Ver incidentes desde tu cuenta.',
      );
    }
  }

  @override
  Future<List<IncidentCategory>> loadCategories({
    required String userId,
  }) async {
    final client = _client;
    _checkSession(client, userId);
    final rows = await client
        .from('categories')
        .select('id,name')
        .order('id', ascending: true)
        .timeout(const Duration(seconds: 15));
    _checkSession(client, userId);
    return rows
        .map((row) => IncidentCategory(row['id'] as int, row['name'] as String))
        .toList(growable: false);
  }

  @override
  Future<List<IncidentRecord>> loadPage({
    required String userId,
    required int offset,
    required int limit,
  }) async {
    final client = _client;
    _checkSession(client, userId);
    if (offset < 0 || limit < 1 || limit > 200) {
      throw ArgumentError('Página inválida.');
    }
    final rows = await client
        .from('incidents')
        .select(_columns)
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + limit - 1)
        .timeout(const Duration(seconds: 15));
    _checkSession(client, userId);
    return rows.map(IncidentRecord.fromPublicJson).toList(growable: false);
  }

  @override
  Future<ReportLocation> locate() async {
    try {
      return await MobileIncidentServices().locate();
    } on ReportFailure catch (failure) {
      if (failure.message.contains('guardar la zona del incidente')) {
        throw const ReportFailure(
          'Permite la ubicación para mostrar tu posición y las distancias.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> openPermissions({bool locationService = false}) async {
    final opened = locationService
        ? await Geolocator.openLocationSettings()
        : await Geolocator.openAppSettings();
    if (!opened) {
      throw const ReportFailure('No pudimos abrir los ajustes del teléfono.');
    }
  }
}
