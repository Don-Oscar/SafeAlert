import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/incident_record.dart';
import '../../domain/incident_report.dart';
import 'map_attribution.dart';

/// Reports at identical approximate coordinates share a selectable marker.
/// This only avoids overlapping points; it is not zoom-based clustering.
class IncidentMapGroup {
  IncidentMapGroup(List<IncidentRecord> incidents)
    : incidents = List.unmodifiable(incidents);

  final List<IncidentRecord> incidents;
  double get latitude => incidents.first.latitude;
  double get longitude => incidents.first.longitude;
  String get id =>
      '${latitude.toStringAsFixed(3)},'
      '${longitude.toStringAsFixed(3)}';
  bool get hasActive => incidents.any((incident) => !incident.isResolved);
}

List<IncidentMapGroup> groupIncidentMarkers(List<IncidentRecord> incidents) {
  final groups = <String, List<IncidentRecord>>{};
  for (final incident in incidents) {
    final key =
        '${incident.latitude.toStringAsFixed(3)},'
        '${incident.longitude.toStringAsFixed(3)}';
    groups.putIfAbsent(key, () => []).add(incident);
  }
  return groups.values.map(IncidentMapGroup.new).toList(growable: false);
}

class IncidentMapViewData {
  const IncidentMapViewData({
    required this.groups,
    required this.location,
    required this.centerRequest,
    required this.onGroupTap,
    this.selectedGroupId,
  });

  final List<IncidentMapGroup> groups;
  final ReportLocation? location;
  final int centerRequest;
  final ValueChanged<IncidentMapGroup> onGroupTap;
  final String? selectedGroupId;
}

typedef IncidentMapBuilder =
    Widget Function(BuildContext context, IncidentMapViewData data);

/// Give upper controls and lower tile errors separate scrollable regions.
double mapOverlayMaxHeight(BuildContext context, Size size) {
  final available =
      size.height -
      MapAttribution.controlsBottomInset(context, width: size.width) -
      AppSpacing.xl;
  return (available / 2)
      .clamp(AppSpacing.touchTarget, double.infinity)
      .toDouble();
}

class IncidentMapCanvas extends StatefulWidget {
  const IncidentMapCanvas({super.key, required this.data, this.tileProvider});
  final IncidentMapViewData data;
  // Allows testing the real FlutterMap with local images and no tile requests.
  final TileProvider? tileProvider;

  @override
  State<IncidentMapCanvas> createState() => _IncidentMapCanvasState();
}

class _IncidentMapCanvasState extends State<IncidentMapCanvas> {
  final _map = MapController();
  final _resetTiles = StreamController<void>.broadcast();
  late final TileProvider _tiles =
      widget.tileProvider ??
      NetworkTileProvider(
        headers: {'User-Agent': 'SafeAlert/0.7.0 (com.example.safealert)'},
        attemptDecodeOfHttpErrorResponses: false,
        cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
          maxCacheSize: 64 * 1024 * 1024,
        ),
      );
  bool _ready = false;
  bool _hasInitialIncidentPosition = false;
  bool _tilesLoading = true;
  bool _tilesError = false;
  bool _statusScheduled = false;
  bool _pendingTileError = false;

  LatLng get _initialCenter {
    final location = widget.data.location;
    if (location != null) return LatLng(location.latitude, location.longitude);
    if (widget.data.groups.isNotEmpty) {
      final group = widget.data.groups.first;
      return LatLng(group.latitude, group.longitude);
    }
    return const LatLng(-9.19, -75.015);
  }

  @override
  void didUpdateWidget(IncidentMapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final location = widget.data.location;
    final oldLocation = oldWidget.data.location;
    if (location != null &&
        (oldLocation == null ||
            oldLocation.latitude != location.latitude ||
            oldLocation.longitude != location.longitude ||
            widget.data.centerRequest != oldWidget.data.centerRequest)) {
      _moveTo(LatLng(location.latitude, location.longitude));
    } else if (location == null &&
        !_hasInitialIncidentPosition &&
        widget.data.groups.isNotEmpty) {
      _hasInitialIncidentPosition = true;
      final group = widget.data.groups.first;
      _moveTo(LatLng(group.latitude, group.longitude));
    }
  }

  void _moveTo(LatLng target) {
    if (_ready && mounted) _map.move(target, 14);
  }

  void _tileFinished({required bool failed}) {
    _pendingTileError = _pendingTileError || failed;
    if (_statusScheduled || (!_tilesLoading && (!failed || _tilesError))) {
      return;
    }
    _statusScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _statusScheduled = false;
      if (!mounted) return;
      setState(() {
        _tilesLoading = false;
        _tilesError = _tilesError || _pendingTileError;
        _pendingTileError = false;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _retryTiles() {
    setState(() {
      _tilesError = false;
      _pendingTileError = false;
      _tilesLoading = true;
    });
    _resetTiles.add(null);
  }

  @override
  void dispose() {
    _ready = false;
    _map.dispose();
    _resetTiles.close();
    // TileLayer owns and disposes the TileProvider.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final location = data.location;
    return LayoutBuilder(
      builder: (context, bounds) {
        return Stack(
          children: [
            FlutterMap(
              key: const ValueKey('osm_incidents_map'),
              mapController: _map,
              options: MapOptions(
                initialCenter: _initialCenter,
                initialZoom: location != null || data.groups.isNotEmpty
                    ? 14
                    : 5,
                minZoom: 3,
                maxZoom: 19,
                backgroundColor: AppColors.backgroundSecondary,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onMapReady: () {
                  _ready = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    _hasInitialIncidentPosition = widget.data.groups.isNotEmpty;
                    if (widget.data.location != null ||
                        widget.data.groups.isNotEmpty) {
                      _moveTo(_initialCenter);
                    }
                  });
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.safealert',
                  tileProvider: _tiles,
                  maxNativeZoom: 19,
                  panBuffer: 0,
                  keepBuffer: 1,
                  reset: _resetTiles.stream,
                  evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
                  errorTileCallback: (_, _, _) => _tileFinished(failed: true),
                  tileBuilder: (context, tileWidget, tile) {
                    if (tile.loadFinishedAt != null) {
                      _tileFinished(failed: tile.loadError);
                    }
                    return tileWidget;
                  },
                ),
                MarkerLayer(
                  markers: [
                    if (location != null)
                      Marker(
                        key: const ValueKey('observer_location'),
                        point: LatLng(location.latitude, location.longitude),
                        width: 26,
                        height: 26,
                        child: Tooltip(
                          message: 'Tu ubicación aproximada',
                          child: Semantics(
                            label: 'Tu ubicación aproximada',
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.navigation,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.background,
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    for (final group in data.groups)
                      Marker(
                        key: ValueKey('incident_${group.id}'),
                        point: LatLng(group.latitude, group.longitude),
                        alignment: Alignment.topCenter,
                        width: 48,
                        height: 48,
                        child: Semantics(
                          button: true,
                          selected: data.selectedGroupId == group.id,
                          label: group.incidents.length > 1
                              ? '${group.incidents.length} incidentes en esta ubicación, '
                                    '${group.hasActive ? 'incluye activos' : 'todos resueltos'}'
                              : '${group.incidents.first.category}, '
                                    '${group.hasActive ? 'Activa' : 'Resuelta'}',
                          child: GestureDetector(
                            key: ValueKey(
                              'osm_marker_${group.incidents.first.id}',
                            ),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => data.onGroupTap(group),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (data.selectedGroupId == group.id)
                                  Positioned.fill(
                                    child: DecoratedBox(
                                      key: ValueKey(
                                        'selected_marker_${group.incidents.first.id}',
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.background,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.textPrimary,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                  ),
                                Icon(
                                  Icons.location_on,
                                  size: data.selectedGroupId == group.id
                                      ? 44
                                      : 40,
                                  color: group.hasActive
                                      ? AppColors.active
                                      : AppColors.resolved,
                                ),
                                if (group.incidents.length > 1)
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: DecoratedBox(
                                      decoration: const BoxDecoration(
                                        color: AppColors.background,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(
                                          AppSpacing.xxs,
                                        ),
                                        child: Text(
                                          '${group.incidents.length}',
                                          style: const TextStyle(
                                            fontSize: AppTypography.captionSize,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (_tilesLoading)
              const Align(
                alignment: Alignment.topCenter,
                child: LinearProgressIndicator(
                  key: ValueKey('map_tiles_loading'),
                  semanticsLabel: 'Cargando mapa de OpenStreetMap',
                ),
              ),
            if (_tilesError)
              Positioned(
                left: 12,
                right: 72,
                bottom: MapAttribution.controlsBottomInset(
                  context,
                  width: bounds.maxWidth,
                ),
                child: Material(
                  key: const ValueKey('map_tiles_notice'),
                  color: Theme.of(context).colorScheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.surface),
                    side: const BorderSide(color: AppColors.divider),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: mapOverlayMaxHeight(context, bounds.biggest),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.sm,
                        AppSpacing.xs,
                        AppSpacing.sm,
                        AppSpacing.xxs,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: const Text(
                              'No se pudo cargar parte del mapa. Revisa tu conexión.',
                              key: ValueKey('map_tiles_error'),
                            ),
                          ),
                          TextButton(
                            key: const ValueKey('retry_map_tiles'),
                            onPressed: _retryTiles,
                            child: const Text('Reintentar mapa'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: MapAttribution(),
              ),
            ),
          ],
        );
      },
    );
  }
}
