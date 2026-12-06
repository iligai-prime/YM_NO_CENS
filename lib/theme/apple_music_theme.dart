import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class AppleMusicColors {
  AppleMusicColors._();

  static const Color background = Color(0xFF000000);
  static const Color surface = Color(0xFF1C1C1E);
  static const Color surfaceElevated = Color(0xFF2C2C2E);
  static const Color separator = Color(0xFF2C2C2E);
  static const Color accent = Color(0xFFFA243C);
  static const Color overrideAccent = Color(0xFF32D74B);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF8E8E93);
}

ThemeData buildAppleMusicTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppleMusicColors.background,
    colorScheme: const ColorScheme.dark(
      primary: AppleMusicColors.accent,
      secondary: AppleMusicColors.accent,
      surface: AppleMusicColors.surface,
      onPrimary: Colors.white,
      onSurface: AppleMusicColors.textPrimary,
    ),
    cupertinoOverrideTheme: const CupertinoThemeData(
      brightness: Brightness.dark,
      primaryColor: AppleMusicColors.accent,
      scaffoldBackgroundColor: AppleMusicColors.background,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: AppleMusicColors.textPrimary,
    ),
    dividerColor: AppleMusicColors.separator,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppleMusicColors.surfaceElevated,
      contentTextStyle: const TextStyle(color: AppleMusicColors.textPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
