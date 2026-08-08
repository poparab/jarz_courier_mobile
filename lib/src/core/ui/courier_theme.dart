import 'package:flutter/material.dart';

/// The courier app's visual language.
///
/// Every choice here answers one question: **can a rider read and hit this, one
/// handed, at arm's length, in direct Cairo sun, through a helmet visor?**
///
/// * Light theme only. A dark UI is unreadable outdoors, and "follow system" gets
///   a courier a black screen at noon.
/// * Near-black on near-white body text — maximum luminance contrast, well past
///   WCAG AAA. The brand purple is used for structure, never for text a courier
///   must read.
/// * No elevation-as-information and no thin dividers: neither survives glare.
///   Boundaries are solid fills and 2 px borders.
/// * Nothing tappable is under [minTapTarget]. Material's 48 dp default assumes
///   a still hand indoors.
abstract final class CourierTheme {
  /// Minimum edge of any tap target. Two-thirds bigger than Material's default.
  static const double minTapTarget = 64;

  /// Primary actions get the full width and this height. A courier should be
  /// able to hit "Delivered" without looking.
  static const double primaryActionHeight = 76;

  static const Color ink = Color(0xFF111111);
  static const Color inkSoft = Color(0xFF4A4A4A);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F1F4);
  static const Color border = Color(0xFFBFBFC7);

  /// Brand.
  static const Color brand = Color(0xFF5B2A86);

  /// Semantic colours, all darkened until white text on them is legible in sun.
  static const Color success = Color(0xFF1B6E3C);
  static const Color danger = Color(0xFFB3261E);
  static const Color warning = Color(0xFF8A5300);
  static const Color info = Color(0xFF11556E);

  static ThemeData build() {
    final scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: Brightness.light,
    ).copyWith(
      surface: surface,
      onSurface: ink,
      error: danger,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      textTheme: _textTheme(base.textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: brand,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        toolbarHeight: 64,
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          side: BorderSide(color: border, width: 2),
        ),
        color: surface,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(primaryActionHeight),
          backgroundColor: brand,
          foregroundColor: Colors.white,
          disabledBackgroundColor: surfaceMuted,
          disabledForegroundColor: inkSoft,
          elevation: 0,
          textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(minTapTarget),
          foregroundColor: ink,
          side: const BorderSide(color: ink, width: 2),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(minTapTarget, minTapTarget),
          foregroundColor: brand,
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        labelStyle: const TextStyle(fontSize: 18, color: inkSoft),
        hintStyle: const TextStyle(fontSize: 18, color: inkSoft),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: border, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: border, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: brand, width: 3),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: 16,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        subtitleTextStyle: TextStyle(fontSize: 16, color: inkSoft),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 2,
        space: 2,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: TextStyle(fontSize: 18, color: Colors.white),
        behavior: SnackBarBehavior.floating,
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: brand,
        unselectedItemColor: inkSoft,
        selectedLabelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontSize: 14),
        type: BottomNavigationBarType.fixed,
      ),
    );
  }

  static TextTheme _textTheme(TextTheme base) {
    // Everything one to two steps larger than Material's defaults. A courier
    // holds the phone further away than a desk user and often cannot bring it
    // closer without taking a hand off the bike.
    return base.copyWith(
      displaySmall: base.displaySmall?.copyWith(
        fontSize: 40,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      bodyLarge: base.bodyLarge?.copyWith(fontSize: 20, color: ink),
      bodyMedium: base.bodyMedium?.copyWith(fontSize: 18, color: ink),
      bodySmall: base.bodySmall?.copyWith(fontSize: 16, color: inkSoft),
      labelLarge: base.labelLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
