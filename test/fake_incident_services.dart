import 'dart:async';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:safealert/features/incidents/domain/incident_report.dart';

class FakeIncidentServices implements IncidentServices {
  final drafts = <IncidentDraft>[];
  bool categoriesFail = false, locationFail = false, publishFail = false;
  Uint8List? selectedPhoto = img.encodeJpg(img.Image(width: 16, height: 16));
  Uint8List? recoveredPhoto;
  Completer<String>? pending;
  @override
  Future<List<IncidentCategory>> loadCategories() async {
    if (categoriesFail) throw Exception('network');
    return const [
      IncidentCategory(1, 'Emergencia médica'),
      IncidentCategory(6, 'Riesgo en vía pública o infraestructura'),
    ];
  }

  @override
  Future<Uint8List?> pickPhoto({required bool camera}) async => selectedPhoto;
  @override
  Future<Uint8List?> recoverPhoto() async => recoveredPhoto;
  @override
  Future<ReportLocation> locate() async {
    if (locationFail) {
      throw const ReportFailure(
        'Activa la ubicación del teléfono y vuelve a intentarlo.',
      );
    }
    return ReportLocation(-12.046374, -77.042793);
  }

  @override
  Future<void> openPermissions() async {}
  @override
  Future<String> publish(IncidentDraft draft) async {
    drafts.add(draft);
    if (publishFail) throw TimeoutException('network');
    return pending?.future ?? '40000000-0000-4000-8000-000000000001';
  }
}
