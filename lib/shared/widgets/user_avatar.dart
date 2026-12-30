import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../features/auth/domain/auth_repository.dart';

/// The signed-in account's photo, with the same initials fallback everywhere.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.size = 56});
  final AuthProfile user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = user.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => String.fromCharCode(part.runes.first).toUpperCase())
        .join();
    final fallback = CircleAvatar(
      radius: size / 2,
      backgroundColor: AppColors.backgroundSecondary,
      foregroundColor: AppColors.textPrimary,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          initials.isEmpty ? '?' : initials,
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
    );
    return ExcludeSemantics(
      child: user.photoUrl == null
          ? fallback
          : ClipOval(
              child: Image.network(
                user.photoUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, error, stack) => fallback,
              ),
            ),
    );
  }
}
