import 'package:flutter/material.dart';

import 'app/safealert_app.dart';
import 'features/incidents/data/supabase_incident_live.dart';
import 'app/config/app_config.dart';
import 'features/auth/application/auth_controller.dart';
import 'features/auth/data/supabase_auth_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const config = AppConfig.fromEnvironment();
  final auth = AuthController(
    configured: config.isValid,
    createRepository: () => SupabaseAuthRepository.create(config),
  );
  runApp(SafeAlertApp(auth: auth, watch: watchSupabaseIncidents));
  auth.start();
}
