import 'package:flutter/material.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../app/navigation/app_navigator.dart';
import '../../../app/theme/app_theme.dart';
import '../../incidents/domain/incident_map.dart';
import '../../incidents/domain/incident_record.dart';
import '../../incidents/presentation/incidents_screen.dart';
import '../../incidents/presentation/my_alerts_screen.dart';
import '../../incidents/presentation/widgets/incident_map_canvas.dart';
import '../../profile/presentation/profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.mapServices, this.mapBuilder, this.reader});

  final IncidentMapServices? mapServices;
  final IncidentMapBuilder? mapBuilder;
  final IncidentReader? reader;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  int _refreshRevision = 0;
  bool _reportsOpened = false;
  bool _reportOpen = false;

  Future<void> _report() async {
    if (_reportOpen) return;
    _reportOpen = true;
    await AppNavigator.open(context, AppDestination.reportIncident);
    if (!mounted) return;
    setState(() {
      _reportOpen = false;
      _refreshRevision++;
    });
  }

  void _select(int tab) => setState(() {
    _tab = tab;
    if (tab == 1) _reportsOpened = true;
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _tab != 0) _select(0);
    },
    child: Scaffold(
      key: const ValueKey('screen_home'),
      body: IndexedStack(
        index: _tab,
        children: [
          IncidentsScreen(
            homeMode: true,
            refreshRevision: _refreshRevision,
            services: widget.mapServices,
            mapBuilder: widget.mapBuilder,
            detailReader: widget.reader,
          ),
          _reportsOpened
              ? MyAlertsScreen(
                  reader: widget.reader,
                  refreshRevision: _refreshRevision,
                  onReport: _report,
                )
              : const SizedBox.shrink(),
          _tab == 2 ? const ProfileScreen() : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: Material(
        color: AppColors.background,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Builder(
                  builder: (context) {
                    final largeLabels =
                        MediaQuery.textScalerOf(
                          context,
                        ).scale(AppTypography.captionSize) >
                        AppTypography.captionSize * 1.5;
                    final actions = <Widget>[
                      _NavigationAction(
                        key: const ValueKey('nav_incidents'),
                        horizontal: largeLabels,
                        label: 'Mapa',
                        icon: Icons.map_outlined,
                        selected: _tab == 0,
                        onTap: () => _select(0),
                      ),
                      _NavigationAction(
                        key: const ValueKey('nav_reportIncident'),
                        horizontal: largeLabels,
                        label: 'Reportar',
                        icon: Icons.add,
                        color: AppColors.active,
                        onTap: _report,
                      ),
                      _NavigationAction(
                        key: const ValueKey('nav_myAlerts'),
                        horizontal: largeLabels,
                        label: 'Mis reportes',
                        icon: Icons.list_alt_outlined,
                        selected: _tab == 1,
                        onTap: () => _select(1),
                      ),
                      _NavigationAction(
                        key: const ValueKey('nav_profile'),
                        horizontal: largeLabels,
                        label: 'Perfil',
                        icon: Icons.person_outline,
                        selected: _tab == 2,
                        onTap: () => _select(2),
                      ),
                    ];
                    if (largeLabels) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(children: actions.take(2).toList()),
                          const SizedBox(height: AppSpacing.xs),
                          Row(children: actions.skip(2).toList()),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: actions,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NavigationAction extends StatelessWidget {
  const _NavigationAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
    this.color,
    this.horizontal = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
  final Color? color;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final foreground =
        color ?? (selected ? AppColors.navigation : AppColors.textSecondary);
    final text = Text(
      label,
      textAlign: horizontal ? TextAlign.start : TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: foreground,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
      ),
    );
    final iconWidget = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160),
      padding: EdgeInsets.symmetric(
        horizontal: horizontal ? AppSpacing.xxs : AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color == AppColors.active
            ? AppColors.active
            : selected
            ? AppColors.backgroundSecondary
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Icon(
        icon,
        color: color == AppColors.active ? AppColors.background : foreground,
      ),
    );
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          excludeFromSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.touchTarget,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontal ? AppSpacing.xs : AppSpacing.xxs,
              ),
              child: ExcludeSemantics(
                child: horizontal
                    ? Row(
                        children: [
                          iconWidget,
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(child: text),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          iconWidget,
                          const SizedBox(height: AppSpacing.xxs),
                          text,
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
