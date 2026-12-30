import 'dart:async';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:safealert/features/incidents/domain/incident_record.dart';

IncidentRecord testIncident({
  String id = 'incident-1',
  String userId = 'user-1',
  String category = 'Fuga de agua',
  String description = 'Agua saliendo de una tubería en la vereda.',
  String status = 'ACTIVA',
  String? photo,
}) => IncidentRecord(
  id: id,
  userId: userId,
  category: category,
  description: description,
  status: status,
  createdAt: DateTime.utc(2026, 10, 10, 14, 30),
  latitude: -12.046,
  longitude: -77.043,
  imagePath: photo,
  resolvedAt: status == 'RESUELTA' ? DateTime.utc(2026, 10, 10, 16) : null,
);

class FakeIncidentReader implements IncidentReader {
  List<IncidentRecord> records = [];
  bool failList = false;
  bool failDetail = false;
  bool failPhoto = false;
  bool shared = false;
  int listCalls = 0;
  int detailCalls = 0;
  int photoCalls = 0;
  final owners = <String>[];
  Completer<List<IncidentRecord>>? pendingList;
  Completer<IncidentRecord?>? pendingDetail;
  Uint8List photoBytes = img.encodeJpg(img.Image(width: 16, height: 16));

  @override
  Future<List<IncidentRecord>> loadMine({
    required String userId,
    required int offset,
    required int limit,
  }) async {
    listCalls++;
    owners.add(userId);
    if (failList) throw const IncidentReadFailure('Sin conexión de prueba.');
    if (pendingList != null) return pendingList!.future;
    return records
        .where((record) => record.userId == userId)
        .skip(offset)
        .take(limit)
        .toList();
  }

  @override
  Future<IncidentRecord?> loadDetail({
    required String userId,
    required String incidentId,
  }) async {
    detailCalls++;
    owners.add(userId);
    if (failDetail) throw const IncidentReadFailure('Sin conexión de prueba.');
    if (pendingDetail != null) return pendingDetail!.future;
    return records
        .where(
          (record) =>
              record.id == incidentId && (shared || record.userId == userId),
        )
        .firstOrNull;
  }

  @override
  Future<Uint8List> loadPhoto({
    required String userId,
    required String path,
  }) async {
    photoCalls++;
    owners.add(userId);
    if (failPhoto) throw const IncidentReadFailure('Fotografía no disponible.');
    return photoBytes;
  }
}
