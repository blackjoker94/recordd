import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData dark(bool isArabic) {
    final uiFont = isArabic ? fontArabic : fontInter;
    final typo = AppTypography.forLanguage(isArabic);

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: uiFont,
      scaffoldBackgroundColor: AppColors.canvas,
      canvasColor: AppColors.canvas,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.signalCrimson,
        onPrimary: AppColors.onPrimaryBtn,
        secondary: AppColors.warmAmber,
        onSecondary: AppColors.onWarmAmberContainer,
        surface: AppColors.surface,
        onSurface: AppColors.onSurface,
        outline: AppColors.outline,
        outlineVariant: AppColors.outlineSubtle,
        error: AppColors.signalCrimson,
        onError: AppColors.onPrimaryBtn,
      ),
    );

    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        headlineLarge: typo.headlineLg,
        headlineMedium: typo.headlineMd,
        titleMedium: typo.titleMd,
        bodyMedium: typo.bodyMd,
        bodySmall: typo.bodySm,
        labelLarge: typo.labelLg,
        labelMedium: typo.labelMd,
        labelSmall: typo.labelSm,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.outlineSubtle,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceModal,
        contentTextStyle: typo.bodyMd.copyWith(color: AppColors.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.outline),
        ),
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceModal,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.outline),
        ),
        titleTextStyle: typo.headlineMd,
        contentTextStyle: typo.bodyMd,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.signalCrimson,
        inactiveTrackColor: AppColors.textPrimary.withValues(alpha: 0.85),
        thumbColor: AppColors.signalCrimson,
        overlayColor: AppColors.signalCrimson.withValues(alpha: 0.16),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
    );
  }
}
