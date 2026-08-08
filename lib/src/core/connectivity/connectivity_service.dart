import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/timing_config.dart';

/// Polled reachability check.
///
/// A DNS lookup rather than `connectivity_plus`, for the same reason the POS app
/// does it: "attached to a cell tower" and "packets reach the ERP" are different
/// facts, and only the second one matters here. Egyptian mobile data routinely
/// reports a live connection while nothing gets through.
class ConnectivityService {
  ConnectivityService({Future<bool> Function()? probe})
      : _probe = probe ?? _defaultProbe;

  static Future<bool> _defaultProbe() async {
    try {
      final result = await InternetAddress.lookup('one.one.one.one')
          .timeout(const Duration(seconds: 5));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  final Future<bool> Function() _probe;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  Timer? _timer;
  bool _online = true;

  Stream<bool> get onlineStream => _controller.stream;
  bool get isOnline => _online;

  void startMonitoring() {
    _timer?.cancel();
    _timer = Timer.periodic(PollingIntervals.connectivity, (_) => check());
    check();
  }

  Future<bool> check() async {
    final online = await _probe();
    if (online != _online) {
      _online = online;
      if (!_controller.isClosed) {
        _controller.add(online);
      }
      if (kDebugMode) {
        debugPrint('CONNECTIVITY: ${online ? 'online' : 'offline'}');
      }
    }
    return online;
  }

  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = ConnectivityService();
  service.startMonitoring();
  ref.onDispose(service.dispose);
  return service;
});

final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield service.isOnline;
  yield* service.onlineStream;
});
