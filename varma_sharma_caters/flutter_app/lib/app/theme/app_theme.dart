import 'package:flutter/material.dart';

/// Measured from the original screenshots (docs/01_ASSET_RECOVERY_REPORT.md).
abstract final class AppColors {
  static const cream = Color(0xFFFFF8E8);
  static const red = Color(0xFFB6121B);
  static const gold = Color(0xFFC9A439);
  static const lightGold = Color(0xFFCBB06B);
  static const paleGold = Color(0xFFF5E8C8);
  static const track = Color(0xFFF1E3BC);
  static const brown = Color(0xFF35241C);
  static const disabled = Color(0xFFE4D8CA);
}

/// The bundled font is variable, so the weight axis is set explicitly.
TextStyle textStyle(
  double size, {
  int weight = 400,
  Color color = AppColors.brown,
}) =>
    TextStyle(
      fontFamily: 'NotoTamil',
      fontSize: size,
      height: 1.4,
      color: color,
      fontWeight: FontWeight.values[weight ~/ 100 - 1],
      fontVariations: [FontVariation('wght', weight.toDouble())],
    );

ThemeData buildTheme() {
  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c, width: 1.4),
      );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'NotoTamil',
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.red,
      primary: AppColors.red,
      secondary: AppColors.gold,
      surface: AppColors.cream,
    ),
    scaffoldBackgroundColor: AppColors.cream,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.cream,
      foregroundColor: AppColors.red,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      prefixIconColor: AppColors.gold,
      errorMaxLines: 3,
      enabledBorder: border(AppColors.paleGold),
      disabledBorder: border(AppColors.paleGold),
      focusedBorder: border(AppColors.gold),
      errorBorder: border(AppColors.red),
      focusedErrorBorder: border(AppColors.red),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.red,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.disabled,
        disabledForegroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: textStyle(17, weight: 700),
      ),
    ),
  );
}
