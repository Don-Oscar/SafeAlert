import 'incident_record.dart';
import 'incident_report.dart';

enum IncidentMapFilter { all, active, resolved }

abstract interface class IncidentMapServices {
  Future<List<IncidentCategory>> loadCategories({required String userId});

  Future<List<IncidentRecord>> loadPage({
    required String userId,
    required int offset,
    required int limit,
  });

  Future<ReportLocation> locate();
  Future<void> openPermissions({bool locationService = false});
}
