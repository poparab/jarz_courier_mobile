import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'foreground_location.dart';
import 'models/location_ping.dart';
import 'ping_buffer.dart';
import 'tracking_diagnostics.dart';
import 'tracking_repository.dart';

/// What [FreshFixPusher.pushNow] achieved.
@immutable
class FreshFixResult {
  const FreshFixResult({this.fix, this.uploaded = false});

  /// The fix just taken, or null when the phone could not produce one
  /// (location off, permission refused, no sky).
  final DeliveryFix? fix;

  /// The server now has it. False when the upload failed or there was nothing to
  /// upload — in which case the server's own fix is still the old one.
  final bool uploaded;

  bool get gotFix => fix != null;
}

/// Takes one location fix **and gets it to the server now**.
///
/// The server's action gate judges the courier by the newest ping it *holds*
/// (`CourierTrackingStale` = nothing newer than the max age). A fix that only
/// lives in the next request body does not help when that is the thing the
/// server is complaining about, so a retry has to be preceded by an upload.
///
/// Works on both builds, which is the point: on Android it forces a fix ahead of
/// the foreground service's next tick, and on the web build it is the "Send my
/// location now" button for a courier whose OwnTracks has gone quiet. It reuses
/// the same buffer and uplink the periodic reporter does, so there is no second
/// wire shape.
class FreshFixPusher {
  FreshFixPusher({
    required ForegroundLocationService location,
    required PingBuffer buffer,
    required TrackingRepository tracking,
  })  : _location = location,
        _buffer = buffer,
        _tracking = tracking;

  final ForegroundLocationService _location;
  final PingBuffer _buffer;
  final TrackingRepository _tracking;

  Future<FreshFixResult> pushNow() async {
    final fix = await _location.capture();
    if (fix == null) return const FreshFixResult();

    await _buffer.add(
      LocationPing(
        latitude: fix.latitude,
        longitude: fix.longitude,
        capturedAt: fix.capturedAt,
        accuracyM: fix.accuracyM,
        isMocked: fix.isMocked,
      ),
    );
    await TrackingDiagnostics.recordFix();

    final flushed = await _tracking.flushOnce();
    return FreshFixResult(fix: fix, uploaded: flushed > 0);
  }
}

final freshFixPusherProvider = Provider<FreshFixPusher>((ref) {
  return FreshFixPusher(
    location: ref.watch(foregroundLocationServiceProvider),
    buffer: ref.watch(pingBufferProvider),
    tracking: ref.watch(trackingRepositoryProvider),
  );
});
