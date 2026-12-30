import 'package:flutter/material.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/application/auth_scope.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/incidents/domain/incident_record.dart';
import '../../features/incidents/presentation/incident_detail_screen.dart';
import '../../features/incidents/presentation/incidents_screen.dart';
import '../../features/incidents/presentation/my_alerts_screen.dart';
import '../../features/incidents/presentation/report_incident_screen.dart';
import '../../features/operator/presentation/operator_panel_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import 'app_destination.dart';

abstract final class AppNavigator {
  static MaterialPageRoute<void> _route(AppDestination destination) {
    return MaterialPageRoute<void>(
      settings: RouteSettings(name: destination.name),
      builder: (context) => AuthScope.of(context).user == null
          ? const LoginScreen()
          : switch (destination) {
              AppDestination.splash => const SplashScreen(),
              AppDestination.login => const LoginScreen(),
              AppDestination.home => const HomeScreen(),
              AppDestination.reportIncident => const ReportIncidentScreen(),
              AppDestination.incidents => const IncidentsScreen(),
              AppDestination.myAlerts => const MyAlertsScreen(),
              AppDestination.profile => const ProfileScreen(),
              AppDestination.operatorPanel => const OperatorPanelScreen(),
              AppDestination.incidentDetail => const IncidentDetailScreen(),
            },
    );
  }

  static Future<void> open(
    BuildContext context,
    AppDestination destination,
  ) async {
    await Navigator.of(context).push<void>(_route(destination));
  }

  static void openIncidentDetail(
    BuildContext context,
    String incidentId, {
    IncidentReader? reader,
    bool shared = false,
  }) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: RouteSettings(
          name: AppDestination.incidentDetail.name,
          arguments: incidentId,
        ),
        builder: (context) => AuthScope.of(context).user == null
            ? const LoginScreen()
            : IncidentDetailScreen(
                incidentId: incidentId,
                reader: reader,
                shared: shared,
              ),
      ),
    );
  }

  static void replace(BuildContext context, AppDestination destination) {
    Navigator.of(context).pushReplacement<void, void>(_route(destination));
  }

  static void reset(BuildContext context, AppDestination destination) {
    Navigator.of(
      context,
    ).pushAndRemoveUntil<void>(_route(destination), (_) => false);
  }
}
