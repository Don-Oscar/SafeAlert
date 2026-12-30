import 'package:flutter/material.dart';
import '../../app/theme/app_theme.dart';

/// Compact identity shared by the entry screens and Android launcher.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.active,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Icon(
        Icons.location_on,
        color: AppColors.background,
        size: size * .65,
      ),
    ),
  );
}
