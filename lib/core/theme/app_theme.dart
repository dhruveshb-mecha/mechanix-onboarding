import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Same palette as the other Mechanix apps (see mechanix-settings), so the
/// first-boot flow looks like the rest of the system.
class AppColors {
  static const Color background = Color(0xFF000000);
  static const Color onBackground = Color(0xFFFFFFFF);
  static const Color onSurface = Color(0xFFDDDDDD);
  static const Color onSurfaceVariant = Color(0xFFADADAD);
  static const Color onSurfaceVariantDark = Color(0xFF636363);
  static const Color backgroundVariant = Color(0xFF212121);
  static const Color backgroundVariantDark = Color(0xFF151515);
  static const Color error = Color(0xFFFF6B6B);
}

class AppTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'Sora',
      primaryColor: AppColors.onSurface,
      scaffoldBackgroundColor: AppColors.background,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      splashColor: Colors.transparent,
      focusColor: Colors.transparent,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.linux: CupertinoPageTransitionsBuilder()},
      ),
      scrollbarTheme: const ScrollbarThemeData(
        radius: Radius.circular(4),
        thickness: WidgetStatePropertyAll(4),
        thumbColor: WidgetStatePropertyAll(AppColors.onSurfaceVariantDark),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.onSurface,
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w600,
          color: AppColors.onBackground,
        ),
        headlineMedium: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: AppColors.onSurface,
        ),
        titleLarge: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w400,
          color: AppColors.onSurface,
        ),
        bodyLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w400,
          color: AppColors.onSurface,
        ),
        bodyMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: AppColors.onSurface,
        ),
        bodySmall: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AppColors.onSurfaceVariant,
        ),
        labelLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w500,
          color: AppColors.onSurface,
        ),
      ),
    );
  }
}
