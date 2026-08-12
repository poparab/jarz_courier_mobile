import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/timing_config.dart';
import 'connectivity_probe_mobile.dart'
    if (dart.library.html) 'connectivity_probe_web.dart' as platform;

/// Polled reachability check.
///
/// The probe itself is platform-specific (see `connectivity_probe_mobile.dart` and
/// its web sibling) because `dart:io` does not exist in a browser. The seam was
/// already here — `_probe` is injected — so this only moves the default.
class ConnectivityService {
  ConnectivityService({Future<bool> Function()? probe})
      : _probe = probe ?? _defaultProbe;

  static Future<bool> _defaultProbe() => platform.probeConnectivity();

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
