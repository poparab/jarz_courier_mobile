import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/localization/app_strings.dart';
import 'package:jarz_courier/src/core/ui/courier_theme.dart';

/// Pumps [child] inside the real app shell — theme, localisation delegates and a
/// `ProviderScope`.
///
/// Uses the production [CourierTheme] rather than a bare `MaterialApp`, because
/// several of the properties under test (tap-target height, text scale) come from
/// the theme.
Future<void> pumpApp(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('ar'),
  List<Override> overrides = const <Override>[],
  Size surfaceSize = const Size(400, 900),
}) async {
  await tester.binding.setSurfaceSize(surfaceSize);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: CourierTheme.build(),
        home: child,
      ),
    ),
  );

  // One extra frame so any localisation / provider resolution settles. Not
  // `pumpAndSettle`, which never returns when a `CircularProgressIndicator` is on
  // screen — and a busy state is exactly what several of these tests assert.
  await tester.pump();
}
