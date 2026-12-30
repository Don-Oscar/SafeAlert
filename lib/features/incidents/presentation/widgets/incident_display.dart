import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/incident_record.dart';

String formatIncidentDate(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final labels = MaterialLocalizations.of(context);
  final date = labels.formatShortDate(local);
  final time = labels.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '$date · $time';
}

class IncidentStatus extends StatelessWidget {
  const IncidentStatus({super.key, required this.incident});

  final IncidentRecord incident;

  @override
  Widget build(BuildContext context) {
    final color = incident.isResolved ? AppColors.resolved : AppColors.active;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Icon(Icons.circle, size: 8, color: color)),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            incident.isResolved ? 'Resuelta' : 'Activa',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }
}
