import 'package:flutter/material.dart';
import '../../../shared/widgets/app_mark.dart';

import '../../../app/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/application/auth_scope.dart';
import '../../../shared/widgets/loading_state.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = AuthScope.of(context);
    return Scaffold(
      key: const ValueKey('screen_splash'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.readingWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppMark(),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Text(
                          'SafeAlert',
                          style: theme.textTheme.headlineLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  if (auth.phase == AuthPhase.loading)
                    const LoadingState(label: 'Abriendo SafeAlert…')
                  else if (auth.phase == AuthPhase.setupRequired) ...[
                    Text(
                      'El acceso no está disponible en esta instalación.',
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Solicita una versión actualizada de SafeAlert.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ] else ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        auth.message ?? 'No se pudo iniciar SafeAlert.',
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton(
                      key: const ValueKey('retry_session'),
                      onPressed: auth.start,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
