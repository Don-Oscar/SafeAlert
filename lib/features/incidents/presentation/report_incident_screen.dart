import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/loading_state.dart';
import '../application/report_controller.dart';
import '../data/mobile_incident_services.dart';
import '../domain/incident_report.dart';

class ReportIncidentScreen extends StatefulWidget {
  const ReportIncidentScreen({super.key, this.services});
  final IncidentServices? services;
  @override
  State<ReportIncidentScreen> createState() => _ReportIncidentScreenState();
}

class _ReportIncidentScreenState extends State<ReportIncidentScreen> {
  late final ReportController report;
  final description = TextEditingController();
  bool leaving = false;

  @override
  void initState() {
    super.initState();
    report = ReportController(widget.services ?? MobileIncidentServices());
    report.initialize();
  }

  @override
  void dispose() {
    description.dispose();
    report.dispose();
    super.dispose();
  }

  Future<void> confirmLeave() async {
    if (report.busy || leaving) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          report.frozen
              ? 'Publicación pendiente de confirmar'
              : '¿Salir del reporte?',
        ),
        content: Text(
          report.frozen
              ? 'El reporte podría haberse guardado. Reintenta la publicación para comprobarlo antes de crear otro. Si sales, perderás esta confirmación.'
              : 'Los datos de este formulario todavía no se han publicado. Se perderán al salir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuar aquí'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (discard != true || !mounted) return;
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Widget errorText(String? message) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.active),
            ),
          ),
        );

  Widget heading(String title, {String? detail}) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (detail != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(detail, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
    ),
  );

  List<Widget> _confirmation() {
    final theme = Theme.of(context);
    final category = report.categories
        .where((item) => item.id == report.categoryId)
        .firstOrNull;
    return [
      const Align(
        alignment: Alignment.centerLeft,
        child: Icon(
          Icons.check_circle_outline,
          size: AppSpacing.xxxl,
          color: AppColors.resolved,
          semanticLabel: 'Publicación completada',
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Text('Incidente publicado', style: theme.textTheme.headlineMedium),
      const SizedBox(height: AppSpacing.xs),
      Text(
        'Tu reporte está activo. Puedes seguirlo desde Mis reportes.',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: AppSpacing.xl),
      const Divider(),
      const SizedBox(height: AppSpacing.xl),
      if (category != null) ...[
        Text(category.name, style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
      ],
      Text(
        report.description.trim(),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        report.photo == null
            ? 'Ubicación aproximada guardada'
            : 'Foto y ubicación aproximada guardadas',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: AppSpacing.xl),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Listo'),
      ),
      const SizedBox(height: AppSpacing.xs),
      TextButton(
        onPressed: () {
          description.clear();
          report.reset();
        },
        child: const Text('Crear otro reporte'),
      ),
      const SizedBox(height: AppSpacing.xl),
      Text('Referencia', style: theme.textTheme.bodySmall),
      const SizedBox(height: AppSpacing.xxs),
      SelectableText(
        report.incidentId!,
        key: const ValueKey('published_incident_id'),
        style: theme.textTheme.bodySmall,
      ),
    ];
  }

  Widget _photoAttachment(bool locked) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surfaceSoft,
      borderRadius: BorderRadius.circular(AppRadius.surface),
      border: Border.all(color: AppColors.divider),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (report.photo != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.image),
              child: Image.memory(
                report.photo!,
                key: const ValueKey('incident_photo_preview'),
                height: 200,
                fit: BoxFit.contain,
                semanticLabel: 'Vista previa de la foto adjunta',
                errorBuilder: (_, error, stack) => const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Text(
                    'No se pudo mostrar la vista previa. Selecciona otra foto.',
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            children: [
              TextButton.icon(
                key: const ValueKey('take_photo'),
                onPressed: locked ? null : () => report.pickPhoto(true),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Tomar foto'),
              ),
              TextButton.icon(
                key: const ValueKey('choose_photo'),
                onPressed: locked ? null : () => report.pickPhoto(false),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(report.photo == null ? 'Galería' : 'Cambiar foto'),
              ),
              if (report.photo != null)
                TextButton.icon(
                  onPressed: locked ? null : report.removePhoto,
                  icon: const Icon(Icons.close),
                  label: const Text('Eliminar foto'),
                ),
            ],
          ),
          if (report.picking)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xs),
              child: LinearProgressIndicator(
                semanticsLabel: 'Preparando fotografía',
              ),
            ),
        ],
      ),
    ),
  );

  List<Widget> _form(bool locked) {
    final theme = Theme.of(context);
    return [
      Text(
        'Describe lo que ocurre y señala dónde.',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: AppSpacing.xl),
      heading('Categoría'),
      if (report.loadingCategories)
        const LoadingState(label: 'Cargando categorías…')
      else if (report.categoryError != null) ...[
        errorText(report.categoryError),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: report.loadCategories,
            child: const Text('Reintentar categorías'),
          ),
        ),
      ] else
        Semantics(
          label: 'Categoría del incidente',
          child: DropdownButtonFormField<int>(
            key: ValueKey('category_${report.categoryId}'),
            initialValue: report.categoryId,
            isExpanded: true,
            style: theme.textTheme.bodyLarge,
            itemHeight: null,
            elevation: 0,
            borderRadius: BorderRadius.circular(AppRadius.field),
            decoration: const InputDecoration(
              hintText: 'Selecciona una categoría',
            ),
            items: report.categories
                .map(
                  (category) => DropdownMenuItem(
                    value: category.id,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      child: Text(category.name),
                    ),
                  ),
                )
                .toList(),
            selectedItemBuilder: (context) => report.categories
                .map(
                  (category) => Text(
                    category.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
                .toList(),
            onChanged: locked ? null : report.setCategory,
          ),
        ),
      const SizedBox(height: AppSpacing.xl),
      heading('Descripción'),
      Semantics(
        label: 'Descripción del incidente',
        child: TextField(
          key: const ValueKey('incident_description'),
          controller: description,
          enabled: !locked,
          minLines: 4,
          maxLines: 8,
          maxLength: 4000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: '¿Qué observas? Añade una referencia del lugar.',
            helperText: 'Evita nombres, teléfonos y direcciones particulares.',
            helperMaxLines: 6,
            alignLabelWithHint: true,
          ),
          onChanged: report.setDescription,
        ),
      ),
      const SizedBox(height: AppSpacing.xl),
      heading('Foto', detail: 'Opcional · Una imagen de hasta 5 MB.'),
      _photoAttachment(locked),
      errorText(report.photoError),
      const SizedBox(height: AppSpacing.xxl),
      heading('Ubicación', detail: 'Solo se compartirá la zona aproximada.'),
      if (report.location != null) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xxs),
              child: Icon(
                Icons.location_on_outlined,
                color: AppColors.navigation,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ubicación obtenida', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Latitud: ${report.location!.latitude.toStringAsFixed(3)}',
                    key: const ValueKey('incident_latitude'),
                    style: theme.textTheme.bodyMedium,
                  ),
                  Text(
                    'Longitud: ${report.location!.longitude.toStringAsFixed(3)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('get_location'),
          onPressed: locked ? null : report.locate,
          icon: const Icon(Icons.my_location_outlined),
          label: Text(
            report.locating
                ? 'Obteniendo ubicación…'
                : report.location == null
                ? 'Obtener mi ubicación'
                : 'Actualizar ubicación',
          ),
        ),
      ),
      if (report.locating)
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.sm),
          child: LinearProgressIndicator(
            semanticsLabel: 'Obteniendo ubicación',
          ),
        ),
      errorText(report.locationError),
      if (report.locationError != null || report.photoError != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () async {
              try {
                await report.services.openPermissions();
              } catch (_) {
                // Platform settings may be unavailable in widget tests.
              }
            },
            child: const Text('Abrir ajustes de permisos'),
          ),
        ),
      const SizedBox(height: AppSpacing.xxl),
      const Divider(),
      const SizedBox(height: AppSpacing.xl),
      if (report.publishError != null) ...[
        errorText(report.publishError),
        const SizedBox(height: AppSpacing.sm),
      ],
      if (report.frozen && !report.publishing)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Text(
            'Conservamos este envío para comprobar el resultado sin duplicarlo.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      FilledButton(
        key: const ValueKey('publish_incident'),
        style: FilledButton.styleFrom(backgroundColor: AppColors.active),
        onPressed:
            report.busy || report.loadingCategories || report.categories.isEmpty
            ? null
            : () {
                FocusScope.of(context).unfocus();
                report.publish();
              },
        child: Text(
          report.publishing
              ? 'Publicando…'
              : report.frozen
              ? 'Reintentar publicación'
              : 'Publicar incidente',
        ),
      ),
      if (report.publishing)
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.sm),
          child: LinearProgressIndicator(
            semanticsLabel: 'Publicando incidente',
          ),
        ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        'Visible para las personas con sesión iniciada en SafeAlert.',
        style: theme.textTheme.bodySmall,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: report,
    builder: (context, _) {
      final locked = report.busy || report.frozen;
      final success = report.incidentId != null;
      return PopScope(
        canPop: leaving || (!report.busy && (success || !report.dirty)),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) confirmLeave();
        },
        child: KeyedSubtree(
          // Each phase starts at the top; the draft remains in this State.
          key: ValueKey(success),
          child: AppScaffold(
            key: const ValueKey('screen_reportIncident'),
            title: success ? 'Reporte enviado' : 'Nuevo incidente',
            children: success ? _confirmation() : _form(locked),
          ),
        ),
      );
    },
  );
}
