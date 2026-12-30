import 'package:flutter/material.dart';
import '../../../shared/widgets/app_mark.dart';

import '../../../app/theme/app_theme.dart';
import '../application/auth_scope.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      key: const ValueKey('screen_login'),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.readingWidth,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight > AppSpacing.xl * 2
                        ? constraints.maxHeight - AppSpacing.xl * 2
                        : 0,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const AppMark(),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'SafeAlert',
                              style: theme.textTheme.headlineMedium,
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xxxl,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Incidentes cerca de ti',
                              style: theme.textTheme.headlineLarge,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              'Consulta el mapa y comparte lo que ocurre con una foto y su ubicación.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (auth.message != null) ...[
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                auth.message!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: auth.awaitingGoogle
                                      ? AppColors.textSecondary
                                      : AppColors.warning,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          FilledButton(
                            key: const ValueKey('sign_in_google'),
                            onPressed: auth.busy || auth.awaitingGoogle
                                ? null
                                : auth.signIn,
                            child: Text(
                              auth.busy
                                  ? 'Abriendo Google…'
                                  : auth.awaitingGoogle
                                  ? 'Esperando confirmación…'
                                  : 'Continuar con Google',
                            ),
                          ),
                          if (auth.awaitingGoogle) ...[
                            const SizedBox(height: AppSpacing.xs),
                            TextButton(
                              key: const ValueKey('retry_google'),
                              onPressed: auth.retryGoogle,
                              child: const Text('Volver a intentar'),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'Usaremos tu nombre y foto para tu perfil. Tu correo no se muestra en los incidentes.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
