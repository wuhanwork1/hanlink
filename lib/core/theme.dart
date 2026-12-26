import 'package:flutter/material.dart';

/// HanLink 品牌色与 UU 远程蓝白极简风格调色板。
class AppColors {
  static const Color primary = Color(0xFF2E6BFF);
  static const Color primaryHover = Color(0xFF1F56E3);
  static const Color primaryDark = Color(0xFF4B82FF);

  static const Color lightBg = Color(0xFFF5F7FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSoft = Color(0xFFF2F5FA);
  static const Color lightBorder = Color(0xFFE8ECF4);
  static const Color lightPrimarySoft = Color(0xFFEAF1FF);

  static const Color lightTextMain = Color(0xFF1B2434);
  static const Color lightTextSub = Color(0xFF5D6B85);
  static const Color lightTextMuted = Color(0xFF97A1B5);

  static const Color darkBg = Color(0xFF10151F);
  static const Color darkSurface = Color(0xFF171E2C);
  static const Color darkSoft = Color(0xFF20293B);
  static const Color darkBorder = Color(0xFF263146);
  static const Color darkPrimarySoft = Color(0xFF1E2D4D);

  static const Color darkTextMain = Color(0xFFEEF2F8);
  static const Color darkTextSub = Color(0xFFA5B0C4);
  static const Color darkTextMuted = Color(0xFF6E7A91);

  static const Color green = Color(0xFF17C784);
  static const Color greenSoft = Color(0xFFE7F9F1);
  static const Color greenSoftDark = Color(0xFF13392D);
  static const Color amber = Color(0xFFF59E0B);
  static const Color red = Color(0xFFEF4444);
}

/// 按当前亮度返回对应色值的调色板实例。
class AppPalette {
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surfaceSoft;
  final Color border;
  final Color textMain;
  final Color textSub;
  final Color textMuted;
  final Color primary;
  final Color primarySoft;
  final Color greenSoft;

  const AppPalette._({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceSoft,
    required this.border,
    required this.textMain,
    required this.textSub,
    required this.textMuted,
    required this.primary,
    required this.primarySoft,
    required this.greenSoft,
  });

  factory AppPalette.of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return const AppPalette._(
        isDark: true,
        bg: AppColors.darkBg,
        surface: AppColors.darkSurface,
        surfaceSoft: AppColors.darkSoft,
        border: AppColors.darkBorder,
        textMain: AppColors.darkTextMain,
        textSub: AppColors.darkTextSub,
        textMuted: AppColors.darkTextMuted,
        primary: AppColors.primaryDark,
        primarySoft: AppColors.darkPrimarySoft,
        greenSoft: AppColors.greenSoftDark,
      );
    }
    return const AppPalette._(
      isDark: false,
      bg: AppColors.lightBg,
      surface: AppColors.lightSurface,
      surfaceSoft: AppColors.lightSoft,
      border: AppColors.lightBorder,
      textMain: AppColors.lightTextMain,
      textSub: AppColors.lightTextSub,
      textMuted: AppColors.lightTextMuted,
      primary: AppColors.primary,
      primarySoft: AppColors.lightPrimarySoft,
      greenSoft: AppColors.greenSoft,
    );
  }

  BoxDecoration cardDecoration({double radius = 14}) {
    return BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withAlpha(isDark ? 30 : 10),
          blurRadius: 18,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }
}

ThemeData buildHanLinkLightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: Brightness.light,
  ).copyWith(
    primary: AppColors.primary,
    surface: AppColors.lightSurface,
    onSurface: AppColors.lightTextMain,
  );
  return _buildTheme(scheme, Brightness.light);
}

ThemeData buildHanLinkDarkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primaryDark,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.primaryDark,
    surface: AppColors.darkSurface,
    onSurface: AppColors.darkTextMain,
  );
  return _buildTheme(scheme, Brightness.dark);
}

ThemeData _buildTheme(ColorScheme scheme, Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final textMain = isDark ? AppColors.darkTextMain : AppColors.lightTextMain;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
    dividerColor: isDark ? AppColors.darkBorder : AppColors.lightBorder,
    appBarTheme: AppBarTheme(
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      foregroundColor: textMain,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? AppColors.darkSoft : AppColors.lightSoft,
      hintStyle: TextStyle(
        color: isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted,
        fontSize: 13,
      ),
      labelStyle: TextStyle(
        color: isDark ? AppColors.darkTextSub : AppColors.lightTextSub,
        fontSize: 13,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: textMain,
        side: BorderSide(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
