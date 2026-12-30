import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

import '../../domain/incident_record.dart';
import 'incident_display.dart';

String incidentRelativeTime(DateTime createdAt, {DateTime? now}) {
  final elapsed = (now ?? DateTime.now()).difference(createdAt);
  if (elapsed.inMinutes < 1) return 'Hace un momento';
  if (elapsed.inMinutes < 60) return 'Hace ${elapsed.inMinutes} min';
  if (elapsed.inHours < 24) return 'Hace ${elapsed.inHours} h';
  if (elapsed.inDays == 1) return 'Hace 1 día';
  return 'Hace ${elapsed.inDays} días';
}

String incidentApproximateDistance(double? meters) {
  if (meters == null) return 'Ubicación no disponible';
  if (meters < 100) return 'A menos de 100 m aprox.';
  if (meters < 1000) return 'A ${(meters / 100).round() * 100} m aprox.';
  final kilometers = (meters / 1000).toStringAsFixed(1).replaceAll('.', ',');
  return 'A $kilometers km aprox.';
}

class IncidentMarkerSheet extends StatefulWidget {
  const IncidentMarkerSheet({
    super.key,
    required this.incidents,
    required this.distanceMeters,
    required this.onOpen,
  });

  final List<IncidentRecord> incidents;
  final double? Function(IncidentRecord incident) distanceMeters;
  final ValueChanged<IncidentRecord> onOpen;

  @override
  State<IncidentMarkerSheet> createState() => _IncidentMarkerSheetState();
}

class _IncidentMarkerSheetState extends State<IncidentMarkerSheet> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final incident = widget.incidents[_index];
    final distance = widget.distanceMeters(incident);
    return SafeArea(
      top: false,
      bottom: false,
      child: SingleChildScrollView(
        key: const ValueKey('incident_marker_sheet'),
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
            if (widget.incidents.length > 1) ...[
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('previous_map_incident'),
                    tooltip: 'Incidente anterior en esta ubicación',
                    onPressed: _index == 0
                        ? null
                        : () => setState(() => _index--),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '${_index + 1} de ${widget.incidents.length} '
                      'en esta ubicación',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('next_map_incident'),
                    tooltip: 'Siguiente incidente en esta ubicación',
                    onPressed: _index == widget.incidents.length - 1
                        ? null
                        : () => setState(() => _index++),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(
              incident.category,
              key: const ValueKey('map_sheet_category'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            IncidentStatus(incident: incident),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xxs,
              children: [
                Text(
                  incidentRelativeTime(incident.createdAt),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  incidentApproximateDistance(distance),
                  key: const ValueKey('map_sheet_distance'),
                ),
              ],
            ),
            if (distance != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Distancia en línea recta.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              incident.description.replaceAll(RegExp(r'\s+'), ' ').trim(),
              key: const ValueKey('map_sheet_description'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              incident.approximateAddress?.trim().isNotEmpty == true
                  ? incident.approximateAddress!.trim()
                  : 'Ubicación aprox.: ${incident.latitude.toStringAsFixed(3)}, ${incident.longitude.toStringAsFixed(3)}',
              key: const ValueKey('map_sheet_location'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xl),
            OutlinedButton.icon(
              key: const ValueKey('open_map_incident'),
              onPressed: () => widget.onOpen(incident),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward, size: 20),
              label: const Text('Ver incidente'),
            ),
          ],
        ),
      ),
    );
  }
}
