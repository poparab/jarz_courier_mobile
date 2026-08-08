import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../constants/storage_keys.dart';
import '../diagnostics/error_reporter.dart';

/// Last-known-good server payloads, kept as JSON strings in Hive.
///
/// Reads are *always* served from cache first and then refreshed, because a
/// courier who opens the app in a stairwell must still see the address of the
/// stop they are standing at. A cache miss with no network is the only case where
/// a screen is allowed to show an error.
///
/// JSON strings rather than typed adapters: no codegen, no
/// `TypeAdapter`-registration ordering hazard, and a schema change can never
/// brick an installed app — a record that no longer parses is dropped.
class JsonCache {
  JsonCache(this.boxName);

  final String boxName;

  Future<Box<dynamic>?> _open() async {
    try {
      if (Hive.isBoxOpen(boxName)) return Hive.box(boxName);
      await Hive.initFlutter();
      return await Hive.openBox(boxName);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'JsonCache($boxName)',
        summary: 'Cache unavailable; running network-only',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> writeMap(String key, Map<String, dynamic> value) async {
    final box = await _open();
    try {
      await box?.put(key, jsonEncode(value));
    } catch (_) {
      // A cache write failure must never break the live data flow.
    }
  }

  Future<Map<String, dynamic>?> readMap(String key) async {
    final box = await _open();
    final raw = box?.get(key);
    if (raw is! String || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeList(String key, List<Map<String, dynamic>> value) async {
    final box = await _open();
    try {
      await box?.put(key, jsonEncode(value));
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>?> readList(String key) async {
    final box = await _open();
    final raw = box?.get(key);
    if (raw is! String || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map(Map<String, dynamic>.from)
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> delete(String key) async {
    final box = await _open();
    try {
      await box?.delete(key);
    } catch (_) {}
  }
}

final runCacheProvider =
    Provider<JsonCache>((ref) => JsonCache(HiveBoxes.runCache));
final settingsCacheProvider =
    Provider<JsonCache>((ref) => JsonCache(HiveBoxes.appSettings));
