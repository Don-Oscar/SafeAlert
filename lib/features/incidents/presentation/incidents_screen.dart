import 'package:flutter/material.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../app/theme/app_theme.dart';
import '../../auth/application/auth_scope.dart';
import '../application/incidents_map_controller.dart';
import '../application/incident_live_session.dart';
import '../data/supabase_incident_map_services.dart';
import '../domain/incident_map.dart';
import '../domain/incident_record.dart';
import 'widgets/incident_map_canvas.dart';
import 'widgets/incident_marker_sheet.dart';
import 'widgets/map_attribution.dart';

class IncidentsScreen extends StatefulWidget {
  const IncidentsScreen({
    super.key,
    this.services,
    this.detailReader,
    this.mapBuilder,
    this.homeMode = false,
    this.refreshRevision = 0,
  });

  final bool homeMode;
  final int refreshRevision;
  final IncidentMapServices? services;
  final IncidentReader? detailReader;
  final IncidentMapBuilder? mapBuilder;

  @override
  State<IncidentsScreen> createState() => _IncidentsScreenState();
}

class _IncidentsScreenState extends State<IncidentsScreen>
    with LiveIncidents<IncidentsScreen> {
  @override
  void incidentsChanged(Set<String> ids) {
    _controller.syncLive();
  }

  late final IncidentsMapController _controller = IncidentsMapController(
    widget.services ?? SupabaseIncidentMapServices(),
  );
  int _centerRequest = 0;
  String? _selectedGroupId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = AuthScope.of(context).user?.id;
    if (_controller.userId == userId) return;
    // A sheet can also listen to the controller. Notify after both routes have
    // finished building; build hides the previous account's data immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || AuthScope.of(context).user?.id != userId) return;
      _controller.setUser(userId);
    });
  }

  @override
  void didUpdateWidget(IncidentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshRevision != widget.refreshRevision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.refresh();
      });
    }
  }

  Future<void> _showCategories() async {
    final owner = AuthScope.of(context).user?.id;
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .8,
      ),
      builder: (context) => AttributedMapSheet(
        child: SafeArea(
          top: false,
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              0,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Categoría',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final option in [
                  (0, 'Todas las categorías'),
                  ..._controller.categories.map(
                    (category) => (category.id, category.name),
                  ),
                ])
                  ListTile(
                    key: ValueKey('home_category_${option.$1}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(option.$2),
                    selected: (_controller.categoryId ?? 0) == option.$1,
                    selectedColor: AppColors.navigation,
                    trailing: (_controller.categoryId ?? 0) == option.$1
                        ? const Icon(Icons.check, color: AppColors.navigation)
                        : null,
                    onTap: () => Navigator.pop(context, option.$1),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted ||
        selected == null ||
        AuthScope.of(context).user?.id != owner) {
      return;
    }
    _controller.setCategory(selected == 0 ? null : selected);
  }

  Widget _compactFilters() => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xxs,
    ),
    child: Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final filter in IncidentMapFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      showCheckmark: false,
                      key: ValueKey('map_filter_${filter.name}'),
                      label: Text(switch (filter) {
                        IncidentMapFilter.all => 'Todos',
                        IncidentMapFilter.active => 'Activos',
                        IncidentMapFilter.resolved => 'Resueltos',
                      }),
                      selected: _controller.filter == filter,
                      onSelected: (_) => _controller.setFilter(filter),
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('home_category_filter'),
          tooltip: _controller.categoryId == null
              ? 'Filtrar por categoría'
              : 'Cambiar categoría: ${_controller.categories.firstWhere((c) => c.id == _controller.categoryId).name}',
          onPressed: _controller.categories.isEmpty ? null : _showCategories,
          icon: Icon(
            _controller.categoryId == null ? Icons.tune : Icons.filter_alt,
          ),
        ),
      ],
    ),
  );
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openGroup(IncidentMapGroup group) async {
    final owner = AuthScope.of(context).user?.id;
    if (owner == null) return;
    setState(() => _selectedGroupId = group.id);
    final incident = await showModalBottomSheet<IncidentRecord>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      builder: (sheetContext) => AttributedMapSheet(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (sheetContext, _) {
            if (AuthScope.of(sheetContext).user?.id != owner) {
              return const SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Text('Tu sesión cambió. Vuelve a abrir el mapa.'),
                ),
              );
            }
            return IncidentMarkerSheet(
              incidents: [
                for (final item in group.incidents)
                  _controller.incidents
                          .where((e) => e.id == item.id)
                          .firstOrNull ??
                      item,
              ],
              distanceMeters: _controller.distanceMeters,
              onOpen: (incident) => Navigator.pop(sheetContext, incident),
            );
          },
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _selectedGroupId = null);
    if (incident == null) return;
    if (AuthScope.of(context).user?.id != owner) return;
    AppNavigator.openIncidentDetail(
      context,
      incident.id,
      reader: widget.detailReader,
      shared: true,
    );
  }

  Future<void> _showLocationOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .8,
      ),
      builder: (sheetContext) => AttributedMapSheet(
        child: SafeArea(
          top: false,
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              0,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tu ubicación',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _controller.locationError ??
                      'Obtén tu ubicación para centrar el mapa y calcular '
                          'distancias aproximadas.',
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  key: const ValueKey('retry_map_location'),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _controller.locate();
                  },
                  child: const Text('Obtener ubicación'),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  key: const ValueKey('map_location_settings'),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _controller.openPermissions();
                  },
                  child: const Text('Abrir ajustes de permisos'),
                ),
                TextButton(
                  key: const ValueKey('map_gps_settings'),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _controller.openPermissions(locationService: true);
                  },
                  child: const Text('Abrir ajustes de ubicación (GPS)'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final user = AuthScope.of(context).user;
        final currentAccount = _controller.userId == user?.id;
        final data = IncidentMapViewData(
          groups: currentAccount
              ? groupIncidentMarkers(_controller.visibleIncidents)
              : const [],
          location: currentAccount ? _controller.location : null,
          centerRequest: _centerRequest,
          selectedGroupId: currentAccount ? _selectedGroupId : null,
          onGroupTap: _openGroup,
        );
        if (widget.homeMode) {
          return _homeMap(context, data, currentAccount, user != null);
        }
        return Scaffold(
          key: const ValueKey('screen_incidents'),
          appBar: AppBar(
            title: const Text('Incidentes'),
            actions: [
              IconButton(
                key: const ValueKey('refresh_incidents_map'),
                tooltip: 'Actualizar incidentes',
                onPressed:
                    !currentAccount || _controller.loading || user == null
                    ? null
                    : _controller.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Column(
              children: [
                _filters(context),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        child:
                            widget.mapBuilder?.call(context, data) ??
                            IncidentMapCanvas(
                              key: ValueKey(user?.id),
                              data: data,
                            ),
                      ),
                      if (_controller.loading ||
                          (!currentAccount && user != null))
                        const Align(
                          alignment: Alignment.topCenter,
                          child: LinearProgressIndicator(
                            key: ValueKey('incidents_map_loading'),
                            semanticsLabel: 'Cargando incidentes del mapa',
                          ),
                        ),
                      if (currentAccount) _mapMessage(context),
                      Positioned(
                        right: 16,
                        bottom: MapAttribution.controlsBottomInset(context),
                        child: IconButton.filledTonal(
                          key: const ValueKey('center_map_location'),
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.background,
                            foregroundColor: AppColors.navigation,
                            minimumSize: const Size(48, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadius.button,
                              ),
                            ),
                          ),
                          tooltip: _controller.location == null
                              ? 'Obtener mi ubicación'
                              : 'Centrar en mi ubicación',
                          onPressed:
                              !currentAccount ||
                                  _controller.locating ||
                                  user == null
                              ? null
                              : () {
                                  if (_controller.location != null) {
                                    setState(() => _centerRequest++);
                                  } else {
                                    _showLocationOptions();
                                  }
                                },
                          icon: _controller.locating
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    semanticsLabel: 'Obteniendo ubicación',
                                  ),
                                )
                              : const Icon(Icons.my_location),
                        ),
                      ),
                    ],
                  ),
                ),
                _mapFooter(context),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _homeMap(
    BuildContext context,
    IncidentMapViewData data,
    bool currentAccount,
    bool signedIn,
  ) {
    final busy = !currentAccount || _controller.loading || !signedIn;
    final locationReady = currentAccount && _controller.location != null;
    final locationFailed = currentAccount && _controller.locationError != null;
    final enlarged =
        MediaQuery.textScalerOf(context).scale(AppTypography.captionSize) >
        AppTypography.captionSize * 1.5;
    return Scaffold(
      key: const ValueKey('screen_incidents'),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) => Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      child:
                          widget.mapBuilder?.call(context, data) ??
                          IncidentMapCanvas(
                            key: ValueKey(AuthScope.of(context).user?.id),
                            data: data,
                          ),
                    ),
                    Positioned(
                      top: AppSpacing.sm,
                      left: AppSpacing.md,
                      right: AppSpacing.md,
                      child: ConstrainedBox(
                        key: const ValueKey('map_controls_panel'),
                        constraints: BoxConstraints(
                          maxHeight: mapOverlayMaxHeight(
                            context,
                            bounds.biggest,
                          ),
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Material(
                                color: AppColors.background,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.surface,
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        AppSpacing.xs,
                                        AppSpacing.xs,
                                        0,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'SafeAlert',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.titleLarge,
                                                ),
                                                if (!enlarged)
                                                  Text(
                                                    locationReady
                                                        ? 'Explora tu zona'
                                                        : 'Incidentes de tu comunidad',
                                                    style: Theme.of(
                                                      context,
                                                    ).textTheme.bodySmall,
                                                  ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            key: const ValueKey(
                                              'refresh_incidents_map',
                                            ),
                                            tooltip: 'Actualizar incidentes',
                                            onPressed: busy
                                                ? null
                                                : _controller.refresh,
                                            icon: const Icon(Icons.refresh),
                                          ),
                                        ],
                                      ),
                                    ),
                                    _compactFilters(),
                                    if (_controller.categoryId != null)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          AppSpacing.md,
                                          0,
                                          AppSpacing.md,
                                          AppSpacing.xs,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            _controller.categories
                                                .firstWhere(
                                                  (c) =>
                                                      c.id ==
                                                      _controller.categoryId,
                                                )
                                                .name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: AppColors.navigation,
                                                ),
                                          ),
                                        ),
                                      ),
                                    if (_controller.loading ||
                                        (!currentAccount && signedIn))
                                      const LinearProgressIndicator(
                                        key: ValueKey('incidents_map_loading'),
                                        semanticsLabel:
                                            'Cargando incidentes del mapa',
                                      ),
                                  ],
                                ),
                              ),
                              if (currentAccount) ...[
                                const SizedBox(height: AppSpacing.xs),
                                _mapMessage(context, inline: true),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: AppSpacing.md,
                      bottom: MapAttribution.controlsBottomInset(context),
                      child: IconButton.filledTonal(
                        key: const ValueKey('center_map_location'),
                        tooltip: locationFailed
                            ? 'Ubicación no disponible. Ver opciones de ubicación'
                            : locationReady
                            ? 'Centrar en mi ubicación'
                            : 'Obtener mi ubicación',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.background,
                          foregroundColor: locationFailed
                              ? AppColors.warning
                              : AppColors.navigation,
                          minimumSize: const Size(
                            AppSpacing.touchTarget,
                            AppSpacing.touchTarget,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                          ),
                        ),
                        onPressed:
                            !currentAccount || _controller.locating || !signedIn
                            ? null
                            : () {
                                if (locationReady) {
                                  setState(() => _centerRequest++);
                                } else {
                                  _showLocationOptions();
                                }
                              },
                        icon: _controller.locating
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: 'Obteniendo ubicación',
                                ),
                              )
                            : Icon(
                                locationFailed
                                    ? Icons.location_off_outlined
                                    : Icons.my_location,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _mapFooter(context, compact: enlarged),
          ],
        ),
      ),
    );
  }

  Widget _filters(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final filter in IncidentMapFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      key: ValueKey('map_filter_${filter.name}'),
                      label: Text(switch (filter) {
                        IncidentMapFilter.all => 'Todos',
                        IncidentMapFilter.active => 'Activos',
                        IncidentMapFilter.resolved => 'Resueltos',
                      }),
                      selected: _controller.filter == filter,
                      onSelected: (_) => _controller.setFilter(filter),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<int>(
            key: ValueKey('map_category_${_controller.categoryId}'),
            initialValue: _controller.categoryId ?? 0,
            isExpanded: true,
            style: Theme.of(context).textTheme.bodyLarge,
            itemHeight: null,
            elevation: 0,
            borderRadius: BorderRadius.circular(AppRadius.field),
            decoration: const InputDecoration(
              labelText: 'Categoría',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.sm,
              ),
            ),
            selectedItemBuilder: (context) => [
              const Text(
                'Todas las categorías',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              for (final category in _controller.categories)
                Text(
                  category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
            items: [
              const DropdownMenuItem(
                value: 0,
                child: Text('Todas las categorías'),
              ),
              for (final category in _controller.categories)
                DropdownMenuItem(
                  value: category.id,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xs,
                    ),
                    child: Text(category.name),
                  ),
                ),
            ],
            onChanged: _controller.categories.isEmpty
                ? null
                : (id) => _controller.setCategory(id == 0 ? null : id),
          ),
        ],
      ),
    );
  }

  Widget _mapMessage(BuildContext context, {bool inline = false}) {
    final error = _controller.error;
    final empty = !_controller.loading && _controller.visibleIncidents.isEmpty;
    if (error == null && !empty) return const SizedBox.shrink();
    final content = Material(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.surface),
        side: const BorderSide(color: AppColors.divider),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .22,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  error ??
                      (_controller.incidents.isEmpty
                          ? 'Todavía no hay incidentes publicados.'
                          : 'No hay incidentes con estos filtros.'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: error == null
                        ? AppColors.textPrimary
                        : AppColors.warning,
                  ),
                  key: ValueKey(
                    error != null
                        ? 'incidents_map_error'
                        : 'incidents_map_empty',
                  ),
                ),
              ),
              if (error != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('retry_incidents_map'),
                    onPressed: _controller.loading ? null : _controller.refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar'),
                  ),
                ),
              if (error == null &&
                  (_controller.filter != IncidentMapFilter.all ||
                      _controller.categoryId != null))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const ValueKey('clear_map_filters'),
                    onPressed: () {
                      _controller.setFilter(IncidentMapFilter.all);
                      _controller.setCategory(null);
                    },
                    child: const Text('Limpiar filtros'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return inline
        ? content
        : Positioned(top: 12, left: 16, right: 16, child: content);
  }

  Widget _mapFooter(BuildContext context, {bool compact = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            children: [
              _LegendDot(color: AppColors.active, label: 'Activa'),
              _LegendDot(color: AppColors.resolved, label: 'Resuelta'),
              _LegendDot(color: AppColors.navigation, label: 'Tú'),
            ],
          ),
          if (!compact && _controller.locationError != null)
            TextButton(
              key: const ValueKey('map_location_unavailable'),
              onPressed: _showLocationOptions,
              child: const Text('Ubicación no disponible'),
            ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, color: color, size: 8),
      const SizedBox(width: AppSpacing.xxs),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
