import 'package:material_ui/material_ui.dart';

/// 卡通明快风主题（原版视觉：暖黄底 F6E7C8 + 圆角卡片 + 大字号）。
class AppTheme {
  AppTheme._();

  static const Color warmBackground = Color(0xFFF6E7C8);
  static const Color primary = Color(0xFFFF9800);
  static const Color accent = Color(0xFF63B8FF);

  static ThemeData light() {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: primary,
        secondary: accent,
        surface: warmBackground,
      ),
      scaffoldBackgroundColor: const Color(0xFFF1E3C8),
      appBarTheme: const AppBarTheme(
        backgroundColor: warmBackground,
        foregroundColor: Color(0xFF5D4037),
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 16),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
