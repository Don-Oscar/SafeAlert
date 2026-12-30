import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../auth/application/auth_scope.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/user_avatar.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final user = auth.user;
    final theme = Theme.of(context);
    if (user == null) return const SizedBox.shrink();
    return AppScaffold(
      key: const ValueKey('screen_profile'),
      title: 'Perfil',
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UserAvatar(user: user),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.name, style: theme.textTheme.titleLarge),
                  const SizedBox(height: AppSpacing.xxs),
                  Text('Cuenta de Google', style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        const Divider(),
        const SizedBox(height: AppSpacing.xl),
        Text('Correo electrónico', style: theme.textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          user.email ?? 'Correo no disponible',
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Tu correo y los datos de tu cuenta no se muestran en los incidentes.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.xl),
        const Divider(),
        const SizedBox(height: AppSpacing.xl),
        OutlinedButton.icon(
          key: const ValueKey('sign_out'),
          onPressed: auth.busy ? null : auth.signOut,
          icon: const Icon(Icons.logout, size: AppSpacing.lg),
          label: Text(auth.busy ? 'Cerrando sesión…' : 'Cerrar sesión'),
        ),
        if (auth.message != null) ...[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            liveRegion: true,
            child: Text(
              auth.message!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.warning,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
