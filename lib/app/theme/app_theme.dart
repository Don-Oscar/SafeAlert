import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_radius.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

export 'app_colors.dart';
export 'app_radius.dart';
export 'app_spacing.dart';
export 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData get light {
    final colors =
        ColorScheme.fromSeed(
          seedColor: AppColors.textPrimary,
          dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        ).copyWith(
          primary: AppColors.textPrimary,
          onPrimary: AppColors.background,
          primaryContainer: AppColors.backgroundSecondary,
          onPrimaryContainer: AppColors.textPrimary,
          secondary: AppColors.navigation,
          onSecondary: AppColors.background,
          secondaryContainer: AppColors.backgroundSecondary,
          onSecondaryContainer: AppColors.textPrimary,
          surface: AppColors.background,
          surfaceContainerLowest: AppColors.background,
          surfaceContainerLow: AppColors.surfaceSoft,
          surfaceContainer: AppColors.backgroundSecondary,
          surfaceContainerHigh: AppColors.disabled,
          surfaceContainerHighest: AppColors.disabled,
          surfaceTint: Colors.transparent,
          onSurface: AppColors.textPrimary,
          onSurfaceVariant: AppColors.textSecondary,
          error: AppColors.active,
          onError: AppColors.background,
          outline: AppColors.textTertiary,
          outlineVariant: AppColors.divider,
        );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final type = AppTypography.apply(base.textTheme);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
    );
    OutlineInputBorder fieldBorder(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: BorderSide(color: color, width: width),
        );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.background,
      visualDensity: VisualDensity.standard,
      textTheme: type,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: AppSpacing.lg,
        titleTextStyle: type.headlineMedium,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.primaryButtonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          disabledBackgroundColor: AppColors.disabled,
          disabledForegroundColor: AppColors.textSecondary,
          textStyle: type.labelLarge,
          elevation: 0,
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.navigation,
          minimumSize: const Size(0, AppSpacing.touchTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          textStyle: type.labelLarge,
          side: const BorderSide(color: AppColors.divider),
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.navigation,
          minimumSize: const Size(
            AppSpacing.touchTarget,
            AppSpacing.touchTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          textStyle: type.labelLarge,
          shape: buttonShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.navigation,
          minimumSize: const Size(
            AppSpacing.touchTarget,
            AppSpacing.touchTarget,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: AppColors.surfaceSoft,
        contentPadding: const EdgeInsets.all(AppSpacing.md),
        border: fieldBorder(AppColors.divider),
        enabledBorder: fieldBorder(AppColors.divider),
        focusedBorder: fieldBorder(AppColors.navigation, width: 1.5),
        errorBorder: fieldBorder(AppColors.active),
        focusedErrorBorder: fieldBorder(AppColors.active, width: 1.5),
        labelStyle: type.bodyLarge,
        hintStyle: type.bodyLarge?.copyWith(color: AppColors.textSecondary),
        helperStyle: type.bodySmall,
        errorStyle: type.bodyMedium?.copyWith(color: AppColors.active),
        errorMaxLines: 4,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.backgroundSecondary,
        selectedColor: AppColors.textPrimary,
        checkmarkColor: AppColors.background,
        labelStyle: type.labelMedium,
        secondaryLabelStyle: type.labelMedium?.copyWith(
          color: AppColors.background,
        ),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.filter),
        ),
        elevation: 0,
        pressElevation: 0,
        surfaceTintColor: Colors.transparent,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xs,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: AppColors.divider,
        modalBarrierColor: Colors.black38,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: type.titleLarge,
        contentTextStyle: type.bodyLarge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.surface),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.navigation,
        linearTrackColor: AppColors.disabled,
        linearMinHeight: 2,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: .5,
        space: 1,
      ),
    );
  }
}
