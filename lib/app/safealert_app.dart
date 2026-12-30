import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../features/splash/presentation/splash_screen.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/auth/application/auth_scope.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/home/presentation/home_screen.dart';
import 'theme/app_theme.dart';
import '../features/incidents/application/incident_live_session.dart';

class SafeAlertApp extends StatelessWidget {
  const SafeAlertApp({super.key, required this.auth, this.watch});
  final WatchIncidents? watch;
  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return AuthScope(
      controller: auth,
      child: ListenableBuilder(
        listenable: auth,
        builder: (context, _) => IncidentLiveSession(
          userId: auth.phase == AuthPhase.ready ? auth.user?.id : null,
          watch: watch,
          child: MaterialApp(
            key: ValueKey('${auth.phase.name}:${auth.user?.id ?? 'guest'}'),
            title: 'SafeAlert',
            debugShowCheckedModeBanner: false,
            locale: const Locale('es'),
            supportedLocales: const [Locale('es')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: AppTheme.light,
            home: auth.phase != AuthPhase.ready
                ? const SplashScreen()
                : auth.user == null
                ? const LoginScreen()
                : const HomeScreen(),
          ),
        ),
      ),
    );
  }
}
