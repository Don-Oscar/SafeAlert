import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';

import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/loading_state.dart';
import '../../auth/application/auth_scope.dart';
import '../application/incident_live_session.dart';
import '../data/supabase_incident_reader.dart';
import '../domain/incident_record.dart';
import 'widgets/incident_display.dart';
import 'widgets/private_incident_photo.dart';

class IncidentDetailScreen extends StatefulWidget {
  const IncidentDetailScreen({
    super.key,
    this.incidentId,
    this.reader,
    this.shared = false,
  });

  final String? incidentId;
  final IncidentReader? reader;
  final bool shared;

  @override
  State<IncidentDetailScreen> createState() => _IncidentDetailScreenState();
}

class _IncidentDetailScreenState extends State<IncidentDetailScreen>
    with LiveIncidents<IncidentDetailScreen> {
  @override
  void incidentsChanged(Set<String> ids) {
    if (ids.isEmpty || ids.contains(widget.incidentId)) setState(_load);
  }

  late final IncidentReader _reader =
      widget.reader ?? SupabaseIncidentReader(shared: widget.shared);
  String? _userId;
  Future<IncidentRecord?>? _incident;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = AuthScope.of(context).user?.id;
    if (_userId != userId) {
      _userId = userId;
      _load();
    }
  }

  @override
  void didUpdateWidget(IncidentDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.incidentId != widget.incidentId) _load();
  }

  void _load() {
    final userId = _userId;
    final id = widget.incidentId;
    _incident = userId == null || id == null
        ? null
        : _reader.loadDetail(userId: userId, incidentId: id);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.incidentId == null) {
      return const AppScaffold(
        key: ValueKey('screen_incidentDetail'),
        title: 'Incidente',
        children: [
          EmptyState(
            title: 'Selecciona un incidente',
            description:
                'Abre un reporte desde el mapa o Mis reportes para consultar su detalle.',
          ),
        ],
      );
    }
    return FutureBuilder<IncidentRecord?>(
      key: ValueKey('${_userId}_${widget.incidentId}'),
      future: _incident,
      builder: (context, snapshot) => AppScaffold(
        key: const ValueKey('screen_incidentDetail'),
        title: 'Incidente',
        actions: [
          IconButton(
            key: const ValueKey('refresh_incident_detail'),
            tooltip: 'Actualizar detalle',
            onPressed:
                _userId == null ||
                    snapshot.connectionState != ConnectionState.done
                ? null
                : () => setState(_load),
            icon: const Icon(Icons.refresh),
          ),
        ],
        children: _contents(context, snapshot),
      ),
    );
  }

  List<Widget> _contents(
    BuildContext context,
    AsyncSnapshot<IncidentRecord?> snapshot,
  ) {
    if (_userId == null) {
      return const [
        EmptyState(
          title: 'Tu sesión ha terminado',
          description: 'Inicia sesión para consultar tus reportes.',
        ),
      ];
    }
    if (!snapshot.hasData && snapshot.connectionState != ConnectionState.done) {
      return const [
        LoadingState(
          key: ValueKey('incident_detail_loading'),
          label: 'Cargando incidente…',
        ),
      ];
    }
    if (snapshot.hasError) {
      return [
        const EmptyState(
          title: 'No se pudo cargar el incidente',
          description: 'Revisa tu conexión y vuelve a intentarlo.',
        ),
        TextButton.icon(
          key: const ValueKey('retry_incident_detail'),
          onPressed: () => setState(_load),
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar'),
        ),
      ];
    }
    final incident = snapshot.data;
    if (incident == null ||
        incident.id != widget.incidentId ||
        (!widget.shared && incident.userId != _userId)) {
      return [
        EmptyState(
          title: 'Incidente no disponible',
          description: widget.shared
              ? 'No encontramos este reporte. Vuelve al mapa y actualiza los incidentes.'
              : 'No encontramos este reporte en tu cuenta. Vuelve a Mis reportes y actualiza la lista.',
        ),
      ];
    }
    final photo = incident.imagePath;
    final resolved = incident.resolvedAt;
    final address = incident.approximateAddress;
    final type = Theme.of(context).textTheme;
    return [
      IncidentStatus(incident: incident),
      const SizedBox(height: AppSpacing.sm),
      Semantics(
        header: true,
        child: Text(incident.category, style: type.headlineMedium),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        'Publicado: ${formatIncidentDate(context, incident.createdAt)}',
        style: type.bodyMedium,
      ),
      if (resolved != null) ...[
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'Resuelto: ${formatIncidentDate(context, resolved)}',
          style: type.bodyMedium,
        ),
      ],
      if (photo != null) ...[
        const SizedBox(height: AppSpacing.xl),
        PrivateIncidentPhoto(reader: _reader, userId: _userId!, path: photo),
      ],
      const SizedBox(height: AppSpacing.xl),
      Semantics(
        header: true,
        child: Text('Descripción', style: type.titleMedium),
      ),
      const SizedBox(height: AppSpacing.xs),
      SelectableText(
        incident.description,
        key: const ValueKey('incident_detail_description'),
        style: type.bodyLarge,
      ),
      const SizedBox(height: AppSpacing.xl),
      const Divider(),
      const SizedBox(height: AppSpacing.xl),
      Semantics(
        header: true,
        child: Text('Ubicación aproximada', style: type.titleMedium),
      ),
      const SizedBox(height: AppSpacing.sm),
      DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceSoft,
          borderRadius: BorderRadius.circular(AppRadius.surface),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (address != null && address.trim().isNotEmpty) ...[
                Text(address, style: type.bodyLarge),
                const SizedBox(height: AppSpacing.sm),
              ],
              SelectableText(
                'Latitud: ${incident.latitude.toStringAsFixed(3)}',
                style: type.bodyMedium?.copyWith(color: AppColors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.xxs),
              SelectableText(
                'Longitud: ${incident.longitude.toStringAsFixed(3)}',
                style: type.bodyMedium?.copyWith(color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.xxl),
      Text('Referencia del incidente', style: type.bodySmall),
      const SizedBox(height: AppSpacing.xxs),
      SelectableText(
        incident.id,
        key: const ValueKey('incident_detail_id'),
        style: type.bodySmall,
      ),
    ];
  }
}
