import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_tokens.dart';

abstract final class AppTypography {
  static TextStyle _base({
    required double size,
    required FontWeight weight,
    double? letterSpacing,
    double? height,
    Color color = AppColors.textPrimary,
    List<FontFeature>? fontFeatures,
  }) {
    // Using Manrope as geometric Nata Sans equivalent (DESIGN.md 3.3).
    // Swap to fontFamily: 'NataSans' once licensed TTFs are placed in assets/fonts/.
    return GoogleFonts.manrope(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      height: height,
      color: color,
      fontFeatures: fontFeatures,
    );
  }

  static TextStyle get displayTitle =>
      _base(size: 32, weight: FontWeight.w800, letterSpacing: -0.6, height: 1.15);

  static TextStyle get pageTitle =>
      _base(size: 24, weight: FontWeight.w800, letterSpacing: -0.4, height: 1.2);

  static TextStyle get sectionTitle =>
      _base(size: 18, weight: FontWeight.w800, height: 1.25);

  static TextStyle get cardTitle =>
      _base(size: 15, weight: FontWeight.w600, height: 1.3);

  static TextStyle get body =>
      _base(size: 14, weight: FontWeight.w400, height: 1.45);

  static TextStyle get bodySmall =>
      _base(size: 12.5, weight: FontWeight.w400, height: 1.4, color: AppColors.textSecondary);

  static TextStyle get label =>
      _base(size: 13, weight: FontWeight.w600, height: 1.2);

  static TextStyle get caption =>
      _base(size: 11, weight: FontWeight.w400, color: AppColors.textMuted);

  static TextStyle get timecode => _base(
        size: 11,
        weight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle get promptMono => GoogleFonts.jetBrainsMono(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.textPrimary,
      );
}

abstract final class AppTheme {
  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.obsidian,
      canvasColor: AppColors.obsidian,
      colorScheme: const ColorScheme.dark(
        surface: AppColors.surfaceElevated,
        primary: AppColors.electricBlue,
        secondary: AppColors.solarOrange,
        error: AppColors.dangerRed,
        onSurface: AppColors.pureWhite,
        onPrimary: AppColors.pureWhite,
        onSecondary: AppColors.obsidian,
      ),
      dividerColor: AppColors.strokeSubtle,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceElevated,
        hintStyle: AppTypography.body.copyWith(color: AppColors.textMuted),
        labelStyle: AppTypography.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusControl),
          borderSide: const BorderSide(color: AppColors.strokeSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusControl),
          borderSide: const BorderSide(color: AppColors.strokeSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusControl),
          borderSide: const BorderSide(color: AppColors.electricBlue, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusControl),
          borderSide: const BorderSide(color: AppColors.dangerRed),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          side: const BorderSide(color: AppColors.strokeSubtle),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceElevated,
        contentTextStyle: AppTypography.body,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusControl),
          side: const BorderSide(color: AppColors.strokeSubtle),
        ),
      ),
    );
  }
}
