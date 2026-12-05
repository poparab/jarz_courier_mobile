import 'package:flutter/material.dart';

/// Jarz brand tokens, the same values as the POS app's `PosBrand` and the
/// Studio's `studio_tokens.dart`, so the courier app reads as the same family.
abstract final class CourierBrand {
  /// Jarz plum. Structure, primary buttons, headers. White on it is 10.4:1.
  static const Color plum = Color(0xFF434057);

  /// A deeper plum for pressed states and the bottom of the header gradient.
  static const Color plumDeep = Color(0xFF2F2C40);

  /// Berry-tinted plum: the far end of the header gradient (white on it 7.9:1).
  static const Color plumBerry = Color(0xFF7A3D5E);

  /// Brand berry, for soft highlights and accents only (too light for text).
  static const Color berry = Color(0xFFEF6B7A);

  /// Berry deep enough to carry white text or sit as text on white (5.0:1).
  static const Color berryDeep = Color(0xFFB8455A);

  static const Color blush = Color(0xFFF7E3EE);
  static const Color gold = Color(0xFF8A6D2F);

  /// Page background: a faint cool grey so white cards lift off it without
  /// heavy shadows.
  static const Color canvas = Color(0xFFF6F5F9);

  /// Hairline for card edges.
  static const Color line = Color(0xFFE3DFEA);

  /// The header gradient used by every app bar and hero panel.
  static const LinearGradient headerGradient = LinearGradient(
    colors: <Color>[plum, plumBerry],
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
  );

  /// The UI face. Tajawal is designed for Arabic first and carries clean Latin
  /// and both digit sets, so one bundled family (≈120 KB) renders identically on
  /// every handset instead of whatever the OEM ships.
  static const String fontFamily = 'Tajawal';
}

/// The courier app's visual language: the Jarz look, tuned for the road.
///
/// Every choice here answers one question: **can a rider read and hit this, one
/// handed, at arm's length, in direct Cairo sun, through a helmet visor?**
///
/// * Light theme only. A dark UI is unreadable outdoors, and "follow system" gets
///   a courier a black screen at noon.
/// * Near-black plum ink on white — maximum luminance contrast, well past WCAG
///   AAA. The brand berry is an accent, never text a courier must read.
/// * White cards on a soft canvas with a hairline edge and a faint shadow:
///   boundaries that survive glare without the weight of 2 px borders.
/// * Nothing tappable is under [minTapTarget]. Material's 48 dp default assumes
///   a still hand indoors.
/// * Everything is GPU-cheap: flat fills, one-level shadows, no blur, and a
///   short fade-forward page transition.
abstract final class CourierTheme {
  /// Minimum edge of any tap target. Two-thirds bigger than Material's default.
  static const double minTapTarget = 64;

  /// Primary actions get the full width and this height. A courier should be
  /// able to hit "Delivered" without looking.
  static const double primaryActionHeight = 76;

  /// Corner radii: cards and big buttons share one, pills are fully round.
  static const double radius = 18;
  static const double radiusSmall = 12;

  /// Body ink: plum-black, 16:1 on white.
  static const Color ink = Color(0xFF1C1A27);

  /// Secondary ink: 8.5:1 on white, still AAA.
  static const Color inkSoft = Color(0xFF4E4A5E);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1EFF5);
  static const Color border = Color(0xFFCAC5D6);

  /// Brand.
  static const Color brand = CourierBrand.plum;
  static const Color accent = CourierBrand.berry;

  /// Semantic colours, all darkened until white text on them is legible in sun.
  static const Color success = Color(0xFF1B6E3C);
  static const Color danger = Color(0xFFB3261E);
  static const Color warning = Color(0xFF8A5300);
  static const Color info = Color(0xFF11556E);

  /// The soft shadow under cards and the action bar. One level, no spread.
  static List<BoxShadow> softShadow([double strength = 1]) => <BoxShadow>[
        BoxShadow(
          color: CourierBrand.plum.withValues(alpha: 0.10 * strength),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ];

  static ThemeData build({
    String? fontFamily = CourierBrand.fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: Brightness.light,
    ).copyWith(
      primary: brand,
      onPrimary: Colors.white,
      secondary: CourierBrand.berryDeep,
      onSecondary: Colors.white,
      secondaryContainer: CourierBrand.blush,
      onSecondaryContainer: const Color(0xFF4A1F2B),
      tertiary: CourierBrand.gold,
      surface: surface,
      onSurface: ink,
      surfaceTint: Colors.transparent,
      outlineVariant: CourierBrand.line,
      error: danger,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: CourierBrand.canvas,
      visualDensity: VisualDensity.standard,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );

    return base.copyWith(
      textTheme: _textTheme(base.textTheme),
      // A short fade + slide everywhere except iOS/macOS, which are left out so
      // PageTransitionsTheme falls back to its native Cupertino swipe-back.
      // (Naming CupertinoPageTransitionsBuilder here breaks one of the two
      // Flutter versions in use: CI's 3.35 exports it from material, 3.44 only
      // from cupertino.) Nothing blurred or scaled per frame.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        // Solid plum fallback; `brandAppBar` paints the gradient on top.
        backgroundColor: brand,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: const IconThemeData(color: Colors.white, size: 28),
        actionsIconTheme: const IconThemeData(color: Colors.white, size: 28),
        toolbarHeight: 64,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: CourierBrand.line),
        ),
        color: surface,
        surfaceTintColor: Colors.transparent,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(primaryActionHeight),
          backgroundColor: brand,
          foregroundColor: Colors.white,
          disabledBackgroundColor: surfaceMuted,
          disabledForegroundColor: inkSoft,
          elevation: 0,
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
          shape: buttonShape,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(minTapTarget),
          backgroundColor: brand,
          foregroundColor: Colors.white,
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(minTapTarget),
          foregroundColor: brand,
          backgroundColor: surface,
          side: const BorderSide(color: brand, width: 2),
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(minTapTarget, minTapTarget),
          foregroundColor: brand,
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSmall),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(56, 56),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: brand,
        foregroundColor: Colors.white,
        elevation: 3,
        highlightElevation: 6,
        extendedSizeConstraints: const BoxConstraints.tightFor(height: 60),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        labelStyle: const TextStyle(fontSize: 18, color: inkSoft),
        floatingLabelStyle: const TextStyle(
          fontSize: 18,
          color: brand,
          fontWeight: FontWeight.w700,
        ),
        hintStyle: const TextStyle(fontSize: 18, color: inkSoft),
        prefixIconColor: brand,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius - 4),
          borderSide: const BorderSide(color: border, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius - 4),
          borderSide: const BorderSide(color: border, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius - 4),
          borderSide: const BorderSide(color: brand, width: 2.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius - 4),
          borderSide: const BorderSide(color: danger, width: 2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius - 4),
          borderSide: const BorderSide(color: danger, width: 2.5),
        ),
        errorStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: danger,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: 16,
        iconColor: brand,
        titleTextStyle: TextStyle(
          fontFamily: CourierBrand.fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: CourierBrand.fontFamily,
          fontSize: 16,
          color: inkSoft,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: CourierBrand.line,
        thickness: 1.5,
        space: 2,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: brand,
        linearTrackColor: CourierBrand.line,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSmall + 2),
        ),
        insetPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius + 4),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
        ),
        side: const BorderSide(color: CourierBrand.line),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: brand,
        unselectedItemColor: inkSoft,
        selectedLabelStyle:
            TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontSize: 14),
        type: BottomNavigationBarType.fixed,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: brand.withValues(alpha: 0.94),
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        ),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 14,
        ),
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
        height: 1.15,
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: ink,
        height: 1.2,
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
