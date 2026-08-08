import 'dart:collection';

import 'package:flutter/foundation.dart';

/// One captured problem, kept in a small ring buffer.
@immutable
class ReportedError {
  const ReportedError({
    required this.source,
    required this.summary,
    required this.at,
    this.details,
    this.error,
  });

  final String source;
  final String summary;
  final DateTime at;
  final Map<String, Object?>? details;
  final Object? error;

  @override
  String toString() => '[$source] $summary${error == null ? '' : ' — $error'}';
}

/// The app's single error seam.
///
/// Deliberately *not* Sentry. A courier phone on a metered prepaid SIM should
/// not be uploading crash payloads, and the Sentry DSN/native wiring is a
/// separate decision. Everything funnels through here so attaching Sentry later
/// is one file, not a hundred call sites.
///
/// It also matters that this class never throws and never blocks: it is called
/// from `catch` blocks on the delivery path.
class ErrorReporter {
  ErrorReporter._();

  static final ErrorReporter instance = ErrorReporter._();

  static const int _maxRetained = 100;

  final Queue<ReportedError> _recent = Queue<ReportedError>();

  /// Most recent first. Surfaced on the Tracking Health screen so a supervisor
  /// can read what went wrong without a cable and a laptop.
  List<ReportedError> get recent => _recent.toList().reversed.toList();

  void capture({
    required String source,
    required String summary,
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? details,
  }) {
    final entry = ReportedError(
      source: source,
      summary: summary,
      at: DateTime.now(),
      details: details,
      error: error,
    );

    _recent.addLast(entry);
    while (_recent.length > _maxRetained) {
      _recent.removeFirst();
    }

    // Never swallow silently. A bare `except: return {}` hid a real backend bug
    // for a month on this project; the same trap exists in Dart.
    debugPrint('ERROR $entry');
    if (stackTrace != null && kDebugMode) {
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
    }
  }

  @visibleForTesting
  void clear() => _recent.clear();
}
