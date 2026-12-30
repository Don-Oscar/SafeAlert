import 'dart:typed_data';

class IncidentRecord {
  const IncidentRecord({
    required this.id,
    required this.userId,
    required this.category,
    required this.description,
    required this.status,
    required this.createdAt,
    required this.latitude,
    required this.longitude,
    this.categoryId = 0,
    this.imagePath,
    this.approximateAddress,
    this.resolvedAt,
  });

  final String id;
  final String userId;
  final String category;
  final int categoryId;
  final String description;
  final String status;
  final DateTime createdAt;
  final double latitude;
  final double longitude;
  final String? imagePath;
  final String? approximateAddress;
  final DateTime? resolvedAt;
  bool get isResolved => status == 'RESUELTA';

  factory IncidentRecord.fromJson(Map<String, dynamic> json) {
    return IncidentRecord._fromRow(json, userId: json['user_id'] as String);
  }

  // La lectura compartida no conserva información del autor, aunque una
  // respuesta accidentalmente contenga columnas adicionales.
  factory IncidentRecord.fromPublicJson(Map<String, dynamic> json) {
    return IncidentRecord._fromRow(json, userId: '');
  }

  factory IncidentRecord._fromRow(
    Map<String, dynamic> json, {
    required String userId,
  }) {
    final category = json['category'] as Map<String, dynamic>?;
    return IncidentRecord(
      id: json['id'] as String,
      userId: userId,
      category: category?['name'] as String? ?? 'Categoría no disponible',
      categoryId: (json['category_id'] as num?)?.toInt() ?? 0,
      description: json['description'] as String,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      latitude: double.parse(json['latitude'].toString()),
      longitude: double.parse(json['longitude'].toString()),
      imagePath: json['image_url'] as String?,
      approximateAddress: json['approximate_address'] as String?,
      resolvedAt: json['resolved_at'] == null
          ? null
          : DateTime.parse(json['resolved_at'] as String),
    );
  }
}

class IncidentReadFailure implements Exception {
  const IncidentReadFailure(this.message);
  final String message;
}

abstract interface class IncidentReader {
  Future<List<IncidentRecord>> loadMine({
    required String userId,
    required int offset,
    required int limit,
  });
  Future<IncidentRecord?> loadDetail({
    required String userId,
    required String incidentId,
  });
  Future<Uint8List> loadPhoto({required String userId, required String path});
}
