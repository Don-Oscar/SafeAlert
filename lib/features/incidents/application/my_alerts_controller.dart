import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/incident_record.dart';

class MyAlertsController extends ChangeNotifier {
  MyAlertsController(this.reader);
  final IncidentReader reader;
  static const pageSize = 20;
  String? userId;
  List<IncidentRecord> items = const [];
  String? error;
  bool loading = false;
  bool loadingMore = false;
  bool hasMore = false;
  int _offset = 0;
  int _revision = 0;
  bool _disposed = false;

  void setUser(String? id) {
    if (_disposed || id == userId) return;
    _revision++;
    userId = id;
    items = const [];
    error = null;
    loading = false;
    loadingMore = false;
    hasMore = false;
    _offset = 0;
    _pendingLive = false;
    if (id == null) {
      notifyListeners();
    } else {
      unawaited(refresh());
    }
  }

  Future<void> refresh() => _load(append: false);

  Future<void> loadMore() async {
    if (loading || loadingMore || !hasMore) return;
    await _load(append: true);
  }

  bool _pendingLive = false;
  void syncLive() {
    if (_disposed || userId == null) return;
    if (loading || loadingMore) {
      _pendingLive = true;
      return;
    }
    unawaited(_load(append: false, keepPages: true));
  }

  Future<void> _load({required bool append, bool keepPages = false}) async {
    final owner = userId;
    if (_disposed || owner == null) return;
    final revision = ++_revision;
    if (append) {
      loadingMore = true;
    } else {
      loading = true;
      loadingMore = false;
    }
    error = null;
    notifyListeners();
    try {
      final offset = append ? _offset : 0;
      final page = <IncidentRecord>[];
      final target = keepPages ? _offset : pageSize;
      do {
        final rows = await reader.loadMine(
          userId: owner,
          offset: offset + page.length,
          limit: pageSize,
        );
        if (_disposed || revision != _revision) return;
        page.addAll(rows);
        if (rows.length < pageSize) break;
      } while (page.length < target);
      if (_disposed || revision != _revision) return;
      final byId = {
        if (append)
          for (final item in items) item.id: item,
        for (final item in page)
          if (item.userId == owner) item.id: item,
      };
      items = List.unmodifiable(byId.values);
      _offset = offset + page.length;
      hasMore = page.isNotEmpty && page.length % pageSize == 0;
    } catch (failure) {
      if (_disposed || revision != _revision) return;
      error = failure is IncidentReadFailure
          ? failure.message
          : 'No pudimos cargar tus alertas. Revisa tu conexión y reintenta.';
    } finally {
      if (!_disposed && revision == _revision) {
        loading = false;
        loadingMore = false;
        notifyListeners();
        if (_pendingLive) {
          _pendingLive = false;
          syncLive();
        }
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    super.dispose();
  }
}
