import 'package:flutter/material.dart';

abstract final class AppColors {
  static const obsidian = Color(0xFF191719);
  static const surfaceElevated = Color(0xFF232124);
  static const surfacePressed = Color(0xFF2F2D30);
  static const charcoalMid = Color(0xFF474546);
  static const strokeSubtle = Color(0x66474546);
  static const solarOrange = Color(0xFFF68540);
  static const electricBlue = Color(0xFF4492F1);
  static const pureWhite = Color(0xFFFFFFFF);
  static const signalGreen = Color(0xFF3DD68C);
  static const dangerRed = Color(0xFFF2555A);

  static const textPrimary = pureWhite;
  static const textSecondary = Color(0xA6FFFFFF);
  static const textMuted = Color(0x73FFFFFF);

  static const glassDarkFill = Color(0x66191719);
  static const glassLightFill = Color(0x29FFFFFF);
  static const glassBorder = Color(0x2EFFFFFF);

  static const onboardingGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.56, 0.78, 1.0],
    colors: [electricBlue, Color(0xFF2D598E), obsidian, obsidian],
  );
}

abstract final class AppDimens {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;

  static const radiusTrack = 12.0;
  static const radiusControl = 16.0;
  static const radiusCard = 28.0;
  static const radiusPill = 999.0;

  static const borderHairline = 1.0;
  static const railCollapsed = 72.0;
  static const railExpanded = 240.0;
  static const pagePaddingDesktop = 32.0;
  static const pagePaddingTablet = 24.0;
  static const pagePaddingMobile = 16.0;
}

abstract final class AppMotion {
  static const fast = Duration(milliseconds: 120);
  static const base = Duration(milliseconds: 180);
  static const slow = Duration(milliseconds: 280);
  static const curve = Curves.easeOutCubic;
  static const panelCurve = Curves.easeOutQuart;
}

enum SceneStatus { pending, awaiting, ready, approved, failed }

extension SceneStatusStyle on SceneStatus {
  static SceneStatus fromString(String value) => switch (value) {
        'awaiting' => SceneStatus.awaiting,
        'ready' => SceneStatus.ready,
        'approved' => SceneStatus.approved,
        'failed' => SceneStatus.failed,
        _ => SceneStatus.pending,
      };

  String get apiValue => switch (this) {
        SceneStatus.pending => 'pending',
        SceneStatus.awaiting => 'awaiting',
        SceneStatus.ready => 'ready',
        SceneStatus.approved => 'approved',
        SceneStatus.failed => 'failed',
      };

  Color get color => switch (this) {
        SceneStatus.pending => AppColors.charcoalMid,
        SceneStatus.awaiting => AppColors.solarOrange,
        SceneStatus.ready => AppColors.electricBlue,
        SceneStatus.approved => AppColors.signalGreen,
        SceneStatus.failed => AppColors.dangerRed,
      };

  String get label => switch (this) {
        SceneStatus.pending => 'Belum',
        SceneStatus.awaiting => 'Menunggu file',
        SceneStatus.ready => 'Perlu review',
        SceneStatus.approved => 'Siap',
        SceneStatus.failed => 'Gagal',
      };

  IconData get icon => switch (this) {
        SceneStatus.pending => Icons.radio_button_unchecked,
        SceneStatus.awaiting => Icons.hourglass_top_rounded,
        SceneStatus.ready => Icons.visibility_rounded,
        SceneStatus.approved => Icons.check_circle_rounded,
        SceneStatus.failed => Icons.error_outline_rounded,
      };
}
