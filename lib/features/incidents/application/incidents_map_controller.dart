import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../domain/incident_map.dart';
import '../domain/incident_record.dart';
import '../domain/incident_report.dart';

class IncidentsMapController extends ChangeNotifier {
  IncidentsMapController(this.services);

  final IncidentMapServices services;
  static const pageSize = 200;
  String? userId;
  List<IncidentRecord> incidents = const [];
  List<IncidentCategory> categories = const [];
  IncidentMapFilter filter = IncidentMapFilter.all;
  int? categoryId;
  String? _incidentsError;
  String? _categoriesError;
  String? locationError;
  bool loading = false;
  bool locating = false;
  ReportLocation? location;
  int _revision = 0;
  int _locationRevision = 0;
  bool _disposed = false;

  String? get error {
    final messages = [?_incidentsError, ?_categoriesError];
    return messages.isEmpty ? null : messages.join(' ');
  }

  List<IncidentRecord> get visibleIncidents => List.unmodifiable(
    incidents.where((incident) {
      final statusMatches = switch (filter) {
        IncidentMapFilter.all => true,
        IncidentMapFilter.active => incident.status == 'ACTIVA',
        IncidentMapFilter.resolved => incident.status == 'RESUELTA',
      };
      return statusMatches &&
          (categoryId == null || incident.categoryId == categoryId);
    }),
  );

  void setUser(String? id) {
    if (_disposed || id == userId) return;
    _revision++;
    _locationRevision++;
    _pendingLive = false;
    userId = id;
    incidents = const [];
    categories = const [];
    filter = IncidentMapFilter.all;
    categoryId = null;
    _incidentsError = null;
    _categoriesError = null;
    locationError = null;
    location = null;
    loading = false;
    locating = false;
    notifyListeners();
    if (id != null && id.isNotEmpty) {
      unawaited(refresh());
      unawaited(locate());
    }
  }

  bool _pendingLive = false;
  void syncLive() {
    if (_disposed || userId == null) return;
    if (loading) {
      _pendingLive = true;
      return;
    }
    unawaited(refresh());
  }

  Future<void> refresh() async {
    final user = userId;
    if (_disposed || user == null || user.isEmpty) return;
    final revision = ++_revision;
    loading = true;
    _incidentsError = null;
    _categoriesError = null;
    notifyListeners();
    // El catálogo no retrasa ni bloquea los marcadores si falla.
    await Future.wait([
      _loadIncidents(user, revision),
      _loadCategories(user, revision),
    ]);
  }

  bool _isCurrent(int revision) => !_disposed && revision == _revision;

  Future<void> _loadIncidents(String user, int revision) async {
    try {
      var offset = 0;
      final byId = <String, IncidentRecord>{};
      while (_isCurrent(revision)) {
        final page = await services.loadPage(
          userId: user,
          offset: offset,
          limit: pageSize,
        );
        if (!_isCurrent(revision)) return;
        for (final incident in page) {
          byId[incident.id] = incident;
        }
        offset += page.length;
        if (page.length < pageSize) break;
      }
      if (!_isCurrent(revision)) return;
      incidents = List.unmodifiable(byId.values);
    } catch (failure) {
      if (!_isCurrent(revision)) return;
      _incidentsError = failure is IncidentReadFailure
          ? failure.message
          : 'No pudimos cargar los incidentes. Revisa tu conexión y reintenta.';
    } finally {
      if (_isCurrent(revision)) {
        loading = false;
        notifyListeners();
        if (_pendingLive) {
          _pendingLive = false;
          syncLive();
        }
      }
    }
  }

  Future<void> _loadCategories(String user, int revision) async {
    try {
      final result = await services.loadCategories(userId: user);
      if (!_isCurrent(revision)) return;
      categories = List.unmodifiable(result);
      if (categoryId != null &&
          !categories.any((category) => category.id == categoryId)) {
        categoryId = null;
      }
    } catch (failure) {
      if (!_isCurrent(revision)) return;
      _categoriesError = failure is IncidentReadFailure
          ? failure.message
          : 'No pudimos actualizar las categorías. Puedes reintentar.';
    } finally {
      if (_isCurrent(revision)) {
        notifyListeners();
      }
    }
  }

  Future<void> locate() async {
    if (_disposed || userId == null || userId!.isEmpty) return;
    final revision = ++_locationRevision;
    locating = true;
    locationError = null;
    notifyListeners();
    try {
      final result = await services.locate();
      if (_disposed || revision != _locationRevision) return;
      location = result;
    } catch (failure) {
      if (_disposed || revision != _locationRevision) return;
      locationError = failure is ReportFailure
          ? failure.message
          : 'No pudimos obtener tu ubicación. Puedes reintentar.';
    } finally {
      if (!_disposed && revision == _locationRevision) {
        locating = false;
        notifyListeners();
      }
    }
  }

  Future<void> openPermissions({bool locationService = false}) async {
    if (_disposed) return;
    try {
      await services.openPermissions(locationService: locationService);
    } catch (_) {
      if (_disposed) return;
      locationError = 'No pudimos abrir Ajustes. Ábrelos desde tu teléfono.';
      notifyListeners();
    }
  }

  void setFilter(IncidentMapFilter value) {
    if (_disposed || value == filter) return;
    filter = value;
    notifyListeners();
  }

  void setCategory(int? value) {
    if (_disposed || value == categoryId) return;
    categoryId = value;
    notifyListeners();
  }

  double? distanceMeters(IncidentRecord incident) {
    final origin = location;
    if (origin == null ||
        !incident.latitude.isFinite ||
        !incident.longitude.isFinite ||
        incident.latitude.abs() > 90 ||
        incident.longitude.abs() > 180) {
      return null;
    }
    const radians = math.pi / 180;
    final deltaLat = (incident.latitude - origin.latitude) * radians;
    final deltaLon = (incident.longitude - origin.longitude) * radians;
    final a =
        math.pow(math.sin(deltaLat / 2), 2) +
        math.cos(origin.latitude * radians) *
            math.cos(incident.latitude * radians) *
            math.pow(math.sin(deltaLon / 2), 2);
    return 6371000 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    _locationRevision++;
    super.dispose();
  }
}
