import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../constants/storage_keys.dart';
import 'app_strings.dart';

/// Locale preference, persisted to Hive.
///
/// The default is **Arabic**, not the device locale. A cheap handset sold in
/// Egypt frequently ships set to English, and a courier who cannot read the app
/// has no way to find the language switch. English is opt-in.
class LocaleNotifier extends StateNotifier<Locale> {
  LocaleNotifier(this._box) : super(_load(_box));

  static const Locale defaultLocale = Locale('ar');

  final Box<dynamic>? _box;

  static Locale _load(Box<dynamic>? box) {
    final stored = box?.get(HiveKeys.preferredLocale);
    if (stored is String && stored.isNotEmpty) {
      final match = AppStrings.supportedLocales
          .where((l) => l.languageCode == stored)
          .firstOrNull;
      if (match != null) return match;
    }
    return defaultLocale;
  }

  Future<void> setLocale(Locale locale) async {
    try {
      await _box?.put(HiveKeys.preferredLocale, locale.languageCode);
    } catch (_) {
      // A failed preference write must not stop the switch taking effect now.
    }
    state = locale;
  }
}

final localeNotifierProvider =
    StateNotifierProvider<LocaleNotifier, Locale>((ref) {
  final box = Hive.isBoxOpen(HiveBoxes.appSettings)
      ? Hive.box(HiveBoxes.appSettings)
      : null;
  return LocaleNotifier(box);
});

/// Currency formatter bound to the active locale.
///
/// EGP with no decimals: a courier collects 250, never 250.00, and the extra
/// glyphs cost width on a 5-inch screen in sunlight.
NumberFormat currencyFormatFor(String localeName) {
  return NumberFormat.currency(
    locale: localeName,
    symbol: localeName == 'ar' ? 'ج.م' : 'EGP',
    decimalDigits: 0,
  );
}

String formatMoney(AppStrings strings, num? amount) {
  return currencyFormatFor(strings.localeName).format(amount ?? 0);
}

String formatClock(AppStrings strings, DateTime? at) {
  if (at == null) return '—';
  return DateFormat.Hm(strings.localeName).format(at.toLocal());
}

/// Relative time, localised. Used by the health screen — "last ping 12m ago" is
/// the single most useful diagnostic a courier can read out over the phone.
String formatAgo(AppStrings strings, DateTime? at) {
  if (at == null) return strings.healthNeverPinged;
  final delta = DateTime.now().difference(at);
  if (delta.inMinutes < 1) return strings.timeJustNow;
  if (delta.inMinutes < 60) return strings.timeMinutesAgo(delta.inMinutes);
  if (delta.inHours < 24) return strings.timeHoursAgo(delta.inHours);
  return strings.timeDaysAgo(delta.inDays);
}
