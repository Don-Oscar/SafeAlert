import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

class NavigationRow extends StatelessWidget {
  const NavigationRow({super.key, required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          title: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: AppColors.navigation),
          ),
          trailing: const Icon(
            Icons.chevron_right,
            size: 20,
            color: AppColors.navigation,
          ),
          onTap: onTap,
        ),
        const Divider(),
      ],
    );
  }
}
