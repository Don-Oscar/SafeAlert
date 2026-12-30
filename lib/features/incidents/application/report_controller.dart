import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/incident_report.dart';

class ReportController extends ChangeNotifier {
  ReportController(this.services);
  final IncidentServices services;
  List<IncidentCategory> categories = [];
  int? categoryId;
  String description = '';
  Uint8List? photo;
  ReportLocation? location;
  bool loadingCategories = false,
      picking = false,
      locating = false,
      publishing = false;
  String? categoryError, photoError, locationError, publishError, incidentId;
  IncidentDraft? _attempt;
  bool _disposed = false;
  bool get frozen => _attempt != null;
  bool get busy => picking || locating || publishing;
  bool get dirty =>
      categoryId != null ||
      description.trim().isNotEmpty ||
      photo != null ||
      location != null;
  String? get validationError {
    if (categoryId == null) return 'Selecciona una categoría.';
    if (description.trim().isEmpty) return 'Describe el incidente.';
    if (description.trim().runes.length > 4000) {
      return 'La descripción no debe superar 4000 caracteres.';
    }
    if (location == null) return 'Obtén la ubicación antes de publicar.';
    return null;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  String _message(Object error, String fallback) =>
      error is ReportFailure ? error.message : fallback;
  Future<void> initialize() async {
    await Future.wait([loadCategories(), recoverPhoto()]);
  }

  Future<void> loadCategories() async {
    if (loadingCategories) return;
    loadingCategories = true;
    categoryError = null;
    _changed();
    try {
      categories = await services.loadCategories();
      if (categories.isEmpty) {
        categoryError =
            'No hay categorías disponibles. Reintenta en unos momentos.';
      }
    } catch (error) {
      categoryError = _message(
        error,
        'No se pudieron cargar las categorías. Revisa tu conexión y reintenta.',
      );
    }
    loadingCategories = false;
    _changed();
  }

  Future<void> recoverPhoto() async {
    picking = true;
    _changed();
    try {
      photo = await services.recoverPhoto();
    } catch (error) {
      photoError = _message(
        error,
        'No se pudo recuperar la foto. Puedes seleccionarla nuevamente.',
      );
    }
    picking = false;
    _changed();
  }

  void setCategory(int? value) {
    if (frozen || busy) return;
    categoryId = value;
    publishError = null;
    _changed();
  }

  void setDescription(String value) {
    if (frozen || busy) return;
    description = value;
    publishError = null;
    _changed();
  }

  void removePhoto() {
    if (frozen || busy) return;
    photo = null;
    photoError = null;
    _changed();
  }

  Future<void> pickPhoto(bool camera) async {
    if (frozen || busy) return;
    picking = true;
    photoError = null;
    _changed();
    try {
      final selected = await services.pickPhoto(camera: camera);
      if (selected != null) photo = selected;
    } catch (error) {
      photoError = _message(
        error,
        'No se pudo preparar la foto. Prueba con otra imagen.',
      );
    }
    picking = false;
    _changed();
  }

  Future<void> locate() async {
    if (frozen || busy) return;
    locating = true;
    locationError = null;
    _changed();
    try {
      location = await services.locate();
    } catch (error) {
      locationError = _message(
        error,
        'No se pudo obtener la ubicación. Revisa el permiso y reintenta.',
      );
    }
    locating = false;
    _changed();
  }

  Future<void> publish() async {
    if (busy || incidentId != null) return;
    if (validationError != null) {
      publishError = validationError;
      _changed();
      return;
    }
    _attempt ??= IncidentDraft(
      requestId: const Uuid().v4(),
      categoryId: categoryId!,
      description: description.trim(),
      location: location!,
      photo: photo,
    );
    publishing = true;
    publishError = null;
    _changed();
    try {
      incidentId = await services.publish(_attempt!);
    } catch (error) {
      publishError = _message(
        error,
        'No pudimos confirmar la publicación. Revisa tu conexión y pulsa Reintentar publicación. Se comprobará el mismo envío para evitar duplicados.',
      );
    }
    publishing = false;
    _changed();
  }

  void reset() {
    if (busy) return;
    categoryId = null;
    description = '';
    photo = null;
    location = null;
    _attempt = null;
    incidentId = null;
    photoError = null;
    locationError = null;
    publishError = null;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
