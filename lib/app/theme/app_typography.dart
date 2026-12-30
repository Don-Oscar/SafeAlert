import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Uses the platform's system font; no downloaded fonts or visual packages.
abstract final class AppTypography {
  static const screenSize = 24.0;
  static const contextualSize = 28.0;
  static const sectionSize = 20.0;
  static const compactSectionSize = 18.0;
  static const bodySize = 16.0;
  static const secondarySize = 14.0;
  static const captionSize = 12.0;
  static const buttonSize = 16.0;
  static const statusSize = 14.0;

  static TextTheme apply(TextTheme base) {
    TextStyle style(
      double size,
      FontWeight weight,
      double height,
      Color color,
    ) => base.bodyLarge!.copyWith(
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
      letterSpacing: 0,
    );
    return base.copyWith(
      headlineLarge: style(
        contextualSize,
        FontWeight.w600,
        1.25,
        AppColors.textPrimary,
      ),
      headlineMedium: style(
        screenSize,
        FontWeight.w600,
        1.3,
        AppColors.textPrimary,
      ),
      headlineSmall: style(
        sectionSize,
        FontWeight.w600,
        1.3,
        AppColors.textPrimary,
      ),
      titleLarge: style(
        sectionSize,
        FontWeight.w600,
        1.3,
        AppColors.textPrimary,
      ),
      titleMedium: style(
        compactSectionSize,
        FontWeight.w600,
        1.35,
        AppColors.textPrimary,
      ),
      titleSmall: style(bodySize, FontWeight.w500, 1.4, AppColors.textPrimary),
      bodyLarge: style(bodySize, FontWeight.w400, 1.5, AppColors.textPrimary),
      bodyMedium: style(
        secondarySize,
        FontWeight.w400,
        1.45,
        AppColors.textSecondary,
      ),
      bodySmall: style(
        captionSize,
        FontWeight.w400,
        1.4,
        AppColors.textSecondary,
      ),
      labelLarge: style(
        buttonSize,
        FontWeight.w600,
        1.3,
        AppColors.textPrimary,
      ),
      labelMedium: style(
        statusSize,
        FontWeight.w500,
        1.4,
        AppColors.textPrimary,
      ),
      labelSmall: style(
        captionSize,
        FontWeight.w400,
        1.4,
        AppColors.textSecondary,
      ),
    );
  }
}
