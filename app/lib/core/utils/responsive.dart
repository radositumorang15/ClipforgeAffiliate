import 'package:flutter/widgets.dart';
import '../theme/app_tokens.dart';

enum ScreenClass { mobile, tablet, desktop, wide }

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  ScreenClass get screenClass {
    final w = screenWidth;
    if (w < 600) return ScreenClass.mobile;
    if (w < 1100) return ScreenClass.tablet;
    if (w < 1600) return ScreenClass.desktop;
    return ScreenClass.wide;
  }

  bool get isMobile => screenClass == ScreenClass.mobile;
  bool get isTablet => screenClass == ScreenClass.tablet;
  bool get isDesktop =>
      screenClass == ScreenClass.desktop || screenClass == ScreenClass.wide;

  double get pagePadding => switch (screenClass) {
        ScreenClass.mobile => AppDimens.pagePaddingMobile,
        ScreenClass.tablet => AppDimens.pagePaddingTablet,
        ScreenClass.desktop || ScreenClass.wide => AppDimens.pagePaddingDesktop,
      };
}

String formatDuration(num seconds) {
  final total = seconds.round().clamp(0, 35999);
  final mins = total ~/ 60;
  final secs = total % 60;
  return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}
