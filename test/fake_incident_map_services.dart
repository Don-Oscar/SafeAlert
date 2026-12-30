import 'dart:async';

import 'package:safealert/features/incidents/domain/incident_map.dart';
import 'package:safealert/features/incidents/domain/incident_record.dart';
import 'package:safealert/features/incidents/domain/incident_report.dart';

IncidentRecord mapIncident({
  String id = 'map-1',
  int categoryId = 5,
  String category = 'Fuga de agua',
  String status = 'ACTIVA',
  double latitude = -12.046,
  double longitude = -77.043,
  String? photo,
}) => IncidentRecord(
  id: id,
  userId: '',
  categoryId: categoryId,
  category: category,
  description: 'Descripción pública del incidente $id.',
  status: status,
  createdAt: DateTime.now().subtract(const Duration(minutes: 8)),
  latitude: latitude,
  longitude: longitude,
  imagePath: photo,
);

class FakeIncidentMapServices implements IncidentMapServices {
  List<IncidentRecord> records = [];
  List<IncidentCategory> categories = const [
    IncidentCategory(5, 'Fuga de agua'),
    IncidentCategory(6, 'Riesgo en vía pública o infraestructura'),
  ];
  Completer<List<IncidentRecord>>? pending;
  bool failList = false;
  bool failLocation = false;
  bool gpsDisabled = false;
  int listCalls = 0;
  int locationCalls = 0;
  int settingsCalls = 0;
  int gpsSettingsCalls = 0;
  final users = <String>[];

  @override
  Future<List<IncidentCategory>> loadCategories({
    required String userId,
  }) async => categories;

  @override
  Future<List<IncidentRecord>> loadPage({
    required String userId,
    required int offset,
    required int limit,
  }) async {
    listCalls++;
    users.add(userId);
    if (pending != null) return pending!.future;
    if (failList) throw const IncidentReadFailure('Sin conexión de prueba.');
    return records.skip(offset).take(limit).toList();
  }

  @override
  Future<ReportLocation> locate() async {
    locationCalls++;
    if (gpsDisabled) {
      throw const ReportFailure(
        'Activa la ubicación del teléfono y vuelve a intentarlo.',
      );
    }
    if (failLocation) {
      throw const ReportFailure('Permiso de ubicación denegado.');
    }
    return ReportLocation(-12.045, -77.044);
  }

  @override
  Future<void> openPermissions({bool locationService = false}) async {
    if (locationService) {
      gpsSettingsCalls++;
    } else {
      settingsCalls++;
    }
  }
}
