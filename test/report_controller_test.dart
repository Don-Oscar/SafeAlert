import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:safealert/features/incidents/application/report_controller.dart';
import 'package:safealert/features/incidents/data/mobile_incident_services.dart';
import 'package:safealert/features/incidents/domain/incident_report.dart';
import 'fake_incident_services.dart';

void main() {
  late FakeIncidentServices services;
  late ReportController report;
  setUp(() {
    services = FakeIncidentServices();
    report = ReportController(services);
  });
  tearDown(() => report.dispose());
  Future<void> completeDraft() async {
    await report.initialize();
    report.setCategory(1);
    report.setDescription('  Reporte de prueba  ');
    await report.locate();
  }

  test('Valida categoria, descripcion y ubicacion antes de enviar', () async {
    await report.publish();
    expect(report.publishError, contains('categoría'));
    report.setCategory(1);
    await report.publish();
    expect(report.publishError, contains('Describe'));
    report.setDescription('Texto');
    await report.publish();
    expect(report.publishError, contains('ubicación'));
    expect(services.drafts, isEmpty);
  });
  test(
    'Fallo de categorias y GPS permite reintentar sin perder datos',
    () async {
      services.categoriesFail = true;
      await report.initialize();
      expect(report.categoryError, isNotNull);
      services.categoriesFail = false;
      await report.loadCategories();
      expect(report.categories, hasLength(2));
      report.setDescription('Conservado');
      services.locationFail = true;
      await report.locate();
      expect(report.locationError, contains('Activa'));
      services.locationFail = false;
      await report.locate();
      expect(report.description, 'Conservado');
      expect(report.location!.latitude, -12.046);
      expect(report.location!.longitude, -77.043);
    },
  );
  test(
    'Cancelar selector conserva foto previa y quitar elimina seleccion',
    () async {
      await report.pickPhoto(true);
      final photo = report.photo;
      services.selectedPhoto = null;
      await report.pickPhoto(false);
      expect(report.photo, same(photo));
      report.removePhoto();
      expect(report.photo, isNull);
    },
  );
  test('Recupera foto tras reinicio de actividad Android', () async {
    services.recoveredPhoto = services.selectedPhoto;
    await report.initialize();
    expect(report.photo, same(services.recoveredPhoto));
  });
  test(
    'Doble pulsacion no duplica; recorta descripcion y permite foto opcional',
    () async {
      await completeDraft();
      services.pending = Completer<String>();
      final sending = report.publish();
      await report.publish();
      expect(services.drafts, hasLength(1));
      expect(services.drafts.single.description, 'Reporte de prueba');
      expect(services.drafts.single.photo, isNull);
      services.pending!.complete('saved');
      await sending;
      expect(report.incidentId, 'saved');
    },
  );
  test(
    'Reintento usa mismo UUID, foto y contenido ante resultado incierto',
    () async {
      await completeDraft();
      await report.pickPhoto(true);
      services.publishFail = true;
      await report.publish();
      final draft = services.drafts.single;
      expect(report.publishError, contains('confirmar'));
      expect(report.frozen, isTrue);
      report.setDescription('Cambio');
      report.removePhoto();
      report.setCategory(6);
      services.publishFail = false;
      await report.publish();
      expect(services.drafts.last, same(draft));
      expect(report.description.trim(), 'Reporte de prueba');
      expect(report.incidentId, isNotNull);
    },
  );
  test(
    'Nuevo reporte despues de exito vacia el formulario y cambia UUID',
    () async {
      await completeDraft();
      await report.publish();
      final request = services.drafts.last.requestId;
      report.reset();
      expect(report.dirty, isFalse);
      expect(report.frozen, isFalse);
      report.setCategory(1);
      report.setDescription('Otro');
      await report.locate();
      await report.publish();
      expect(services.drafts.last.requestId, isNot(request));
    },
  );
  test('Descripcion larga rechazada', () async {
    await completeDraft();
    report.setDescription('a' * 4001);
    await report.publish();
    expect(report.publishError, contains('4000'));
    expect(services.drafts, isEmpty);
  });
  test('Foto reencodificada elimina EXIF y conserva dimensiones limitadas', () {
    final source = img.Image(width: 1700, height: 100);
    source.exif.imageIfd.make = 'Private camera data';
    final prepared = prepareReportPhoto(img.encodeJpg(source));
    final decoded = img.decodeJpg(prepared)!;
    expect(decoded.width, 1600);
    expect(decoded.exif.imageIfd.make, isNull);
    expect(prepared.length, lessThan(5 * 1024 * 1024));
  });
  test('Archivo invalido da error util', () {
    expect(
      () => prepareReportPhoto(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<ReportFailure>()),
    );
  });
}
