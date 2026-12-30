import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../app/navigation/app_destination.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/loading_state.dart';
import '../../auth/application/auth_scope.dart';
import '../application/my_alerts_controller.dart';
import '../application/incident_live_session.dart';
import '../data/supabase_incident_reader.dart';
import '../domain/incident_record.dart';
import 'widgets/incident_display.dart';
import 'widgets/private_incident_photo.dart';

class MyAlertsScreen extends StatefulWidget {
  const MyAlertsScreen({
    super.key,
    this.reader,
    this.refreshRevision = 0,
    this.onReport,
  });

  final IncidentReader? reader;
  final int refreshRevision;
  final VoidCallback? onReport;

  @override
  State<MyAlertsScreen> createState() => _MyAlertsScreenState();
}

class _MyAlertsScreenState extends State<MyAlertsScreen>
    with LiveIncidents<MyAlertsScreen> {
  @override
  void incidentsChanged(Set<String> ids) {
    _controller.syncLive();
  }

  late final IncidentReader _reader = widget.reader ?? SupabaseIncidentReader();
  late final MyAlertsController _controller = MyAlertsController(_reader);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.setUser(AuthScope.of(context).user?.id);
  }

  @override
  void didUpdateWidget(MyAlertsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshRevision != widget.refreshRevision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.refresh();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final busy = _controller.loading || _controller.loadingMore;
        final items = _controller.items;
        return Scaffold(
          key: const ValueKey('screen_myAlerts'),
          appBar: AppBar(
            title: const Text('Mis reportes'),
            actions: [
              IconButton(
                key: const ValueKey('refresh_my_alerts'),
                tooltip: 'Actualizar mis reportes',
                onPressed: busy || _controller.userId == null
                    ? null
                    : _controller.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSpacing.readingWidth,
                ),
                child: RefreshIndicator(
                  onRefresh: _controller.refresh,
                  child: ListView.builder(
                    key: const ValueKey('my_alerts_list'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.xs,
                      AppSpacing.xl,
                      AppSpacing.xxl,
                    ),
                    itemCount: items.isEmpty ? 2 : items.length + 2,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_controller.loading && items.isNotEmpty) ...[
                              const LinearProgressIndicator(
                                semanticsLabel: 'Actualizando reportes',
                              ),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            if (_controller.error != null &&
                                items.isNotEmpty) ...[
                              _error(context),
                              const SizedBox(height: AppSpacing.md),
                            ],
                          ],
                        );
                      }
                      if (items.isEmpty) return _emptyContent(context);
                      if (index == items.length + 1) {
                        return Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xl),
                          child: _controller.loadingMore
                              ? const LoadingState(
                                  label: 'Cargando más reportes…',
                                )
                              : _controller.hasMore
                              ? TextButton(
                                  key: const ValueKey('load_more_alerts'),
                                  onPressed: busy ? null : _controller.loadMore,
                                  child: const Text('Cargar más'),
                                )
                              : const SizedBox.shrink(),
                        );
                      }
                      final incident = items[index - 1];
                      final date = DateUtils.dateOnly(
                        incident.createdAt.toLocal(),
                      );
                      final previousDate = index > 1
                          ? DateUtils.dateOnly(
                              items[index - 2].createdAt.toLocal(),
                            )
                          : null;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (date != previousDate)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.lg,
                                bottom: AppSpacing.xxs,
                              ),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatFullDate(date),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w500),
                                ),
                              ),
                            ),
                          _IncidentRow(
                            key: ValueKey('alert_${incident.id}'),
                            incident: incident,
                            reader: _reader,
                            userId: _controller.userId!,
                            onTap: () => AppNavigator.openIncidentDetail(
                              context,
                              incident.id,
                              reader: _reader,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _emptyContent(BuildContext context) {
    if (_controller.userId == null) {
      return const EmptyState(
        title: 'Inicia sesión para ver tus reportes',
        description: 'Tus reportes están asociados a tu cuenta.',
      );
    }
    if (_controller.loading) {
      return const LoadingState(
        key: ValueKey('my_alerts_loading'),
        label: 'Cargando tus reportes…',
      );
    }
    if (_controller.error != null) return _error(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EmptyState(
          title: 'Todavía no tienes reportes',
          description:
              'Aquí podrás consultar el estado de los incidentes que publiques.',
        ),
        FilledButton(
          key: const ValueKey('empty_report_incident'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.active),
          onPressed:
              widget.onReport ??
              () => AppNavigator.open(context, AppDestination.reportIncident),
          child: const Text('Reportar incidente'),
        ),
      ],
    );
  }

  Widget _error(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          _controller.error!,
          key: const ValueKey('my_alerts_error'),
          style: const TextStyle(color: AppColors.warning),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      TextButton.icon(
        key: const ValueKey('retry_my_alerts'),
        onPressed: _controller.loading || _controller.loadingMore
            ? null
            : _controller.refresh,
        icon: const Icon(Icons.refresh),
        label: const Text('Reintentar'),
      ),
    ],
  );
}

class _IncidentRow extends StatelessWidget {
  const _IncidentRow({
    super.key,
    required this.incident,
    required this.reader,
    required this.userId,
    required this.onTap,
  });

  final IncidentRecord incident;
  final IncidentReader reader;
  final String userId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photo = incident.imagePath;
    final theme = Theme.of(context);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(incident.createdAt.toLocal()),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IncidentStatus(incident: incident),
        const SizedBox(height: AppSpacing.xs),
        Text(incident.category, style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          incident.description.replaceAll(RegExp(r'\s+'), ' ').trim(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Semantics(
                label:
                    'Publicado ${formatIncidentDate(context, incident.createdAt)}',
                excludeSemantics: true,
                child: Text(time, style: theme.textTheme.bodySmall),
              ),
            ),
            const ExcludeSemantics(
              child: Icon(
                Icons.chevron_right,
                size: AppSpacing.lg,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.surface),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: LayoutBuilder(
              builder: (context, bounds) {
                if (photo == null) return summary;
                final thumbnail = PrivateIncidentPhoto(
                  reader: reader,
                  userId: userId,
                  path: photo,
                  thumbnail: true,
                );
                final largeText =
                    MediaQuery.textScalerOf(
                      context,
                    ).scale(AppTypography.bodySize) >
                    AppTypography.bodySize * 1.5;
                if (largeText || bounds.maxWidth < 300) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      summary,
                      const SizedBox(height: AppSpacing.sm),
                      thumbnail,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: summary),
                    const SizedBox(width: AppSpacing.md),
                    thumbnail,
                  ],
                );
              },
            ),
          ),
        ),
        const Divider(),
      ],
    );
  }
}
