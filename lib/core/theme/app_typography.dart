import 'package:flutter/material.dart';

import 'app_colors.dart';

const String fontInter = 'Inter';
const String fontArabic = 'IBMPlexSansArabic';
const String fontMono = 'JetBrainsMono';

class AppTypography {
  const AppTypography({
    required this.headlineLg,
    required this.headlineMd,
    required this.titleMd,
    required this.bodyMd,
    required this.bodySm,
    required this.labelLg,
    required this.labelMd,
    required this.labelSm,
    required this.monoTimer,
    required this.monoMd,
    required this.monoSm,
  });

  final TextStyle headlineLg;
  final TextStyle headlineMd;
  final TextStyle titleMd;
  final TextStyle bodyMd;
  final TextStyle bodySm;
  final TextStyle labelLg;
  final TextStyle labelMd;
  final TextStyle labelSm;
  final TextStyle monoTimer;
  final TextStyle monoMd;
  final TextStyle monoSm;

  static const List<FontFeature> _tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static AppTypography forLanguage(bool isArabic) {
    final uiFont = isArabic ? fontArabic : fontInter;
    return AppTypography(
      headlineLg: TextStyle(
        fontFamily: uiFont,
        fontSize: 24,
        fontWeight: isArabic ? FontWeight.w700 : FontWeight.w600,
        height: isArabic ? 36 / 24 : 32 / 24,
        letterSpacing: isArabic ? 0 : -0.25,
        color: AppColors.textPrimary,
      ),
      headlineMd: TextStyle(
        fontFamily: uiFont,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: isArabic ? 30 / 20 : 28 / 20,
        letterSpacing: isArabic ? 0 : -0.2,
        color: AppColors.textPrimary,
      ),
      titleMd: TextStyle(
        fontFamily: uiFont,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: isArabic ? 24 / 16 : 22 / 16,
        letterSpacing: 0,
        color: AppColors.textPrimary,
      ),
      bodyMd: TextStyle(
        fontFamily: uiFont,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: isArabic ? 22 / 14 : 20 / 14,
        letterSpacing: 0,
        color: AppColors.textSecondary,
      ),
      bodySm: TextStyle(
        fontFamily: uiFont,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: isArabic ? 19 / 12 : 18 / 12,
        letterSpacing: 0,
        color: AppColors.textSecondary,
      ),
      labelLg: TextStyle(
        fontFamily: uiFont,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: isArabic ? 22 / 14 : 20 / 14,
        letterSpacing: 0,
        color: AppColors.textPrimary,
      ),
      labelMd: TextStyle(
        fontFamily: uiFont,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: isArabic ? 18 / 12 : 16 / 12,
        letterSpacing: isArabic ? 0 : 0.1,
        color: AppColors.textPrimary,
      ),
      labelSm: TextStyle(
        fontFamily: uiFont,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: isArabic ? 18 / 12 : 14 / 12,
        letterSpacing: isArabic ? 0 : 0.2,
        color: AppColors.textPrimary,
      ),
      monoTimer: const TextStyle(
        fontFamily: fontMono,
        fontSize: 28,
        fontWeight: FontWeight.w600,
        height: 34 / 28,
        letterSpacing: -0.5,
        color: AppColors.textPrimary,
        fontFeatures: _tabular,
      ),
      monoMd: const TextStyle(
        fontFamily: fontMono,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 18 / 13,
        letterSpacing: 0,
        color: AppColors.textPrimary,
        fontFeatures: _tabular,
      ),
      monoSm: const TextStyle(
        fontFamily: fontMono,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 16 / 12,
        letterSpacing: 0.2,
        color: AppColors.textSecondary,
        fontFeatures: _tabular,
      ),
    );
  }
}
