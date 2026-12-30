import 'dart:typed_data';

class IncidentCategory {
  const IncidentCategory(this.id, this.name);
  final int id;
  final String name;
}

class ReportLocation {
  ReportLocation(double latitude, double longitude)
    : latitude = double.parse(latitude.toStringAsFixed(3)),
      longitude = double.parse(longitude.toStringAsFixed(3));
  final double latitude;
  final double longitude;
}

class IncidentDraft {
  const IncidentDraft({
    required this.requestId,
    required this.categoryId,
    required this.description,
    required this.location,
    this.photo,
  });
  final String requestId;
  final int categoryId;
  final String description;
  final ReportLocation location;
  final Uint8List? photo;
}

class ReportFailure implements Exception {
  const ReportFailure(this.message);
  final String message;
}

abstract interface class IncidentServices {
  Future<List<IncidentCategory>> loadCategories();
  Future<Uint8List?> pickPhoto({required bool camera});
  Future<Uint8List?> recoverPhoto();
  Future<ReportLocation> locate();
  Future<void> openPermissions();
  Future<String> publish(IncidentDraft draft);
}
