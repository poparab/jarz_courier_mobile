import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/network/frappe_envelope.dart';

/// What the server hands a courier to point OwnTracks at us.
///
/// The interesting field is [inlineUrl]: an `owntracks:///config?inline=` link
/// that, opened on the iPhone, imports endpoint, credentials, Move mode and the
/// remote-command switches in one tap. Hand configuration is the failure this
/// exists to remove — a device that misses one switch silently ignores every
/// command the server sends, and nothing on our side can tell.
@immutable
class OwnTracksSetup {
  const OwnTracksSetup({
    required this.inlineUrl,
    required this.appStoreUrl,
    required this.ingestUrl,
    required this.trackerId,
  });

  final String inlineUrl;
  final String appStoreUrl;
  final String ingestUrl;
  final String trackerId;

  static OwnTracksSetup fromJson(Map<String, dynamic> json) {
    return OwnTracksSetup(
      inlineUrl: (json['inline_url'] ?? '').toString(),
      appStoreUrl: (json['app_store_url'] ?? '').toString(),
      ingestUrl: (json['ingest_url'] ?? '').toString(),
      trackerId: (json['tracker_id'] ?? '').toString(),
    );
  }
}

/// What the server last heard from this courier's tracker.
///
/// The courier cannot see OwnTracks working — it has no UI of ours — so this is
/// the only proof the setup took. [lastPositionAgeSec] is null, not zero, when
/// nothing was ever received: zero would read as "working perfectly".
@immutable
class TrackingStatus {
  const TrackingStatus({
    required this.lastPositionAgeSec,
    required this.deviceMode,
    required this.desiredMode,
    required this.openStops,
    required this.pinnedStops,
    required this.dutyOpen,
  });

  /// Seconds since the server stored a position, or null if never.
  final double? lastPositionAgeSec;

  /// OwnTracks monitoring mode the device last reported: 1 significant, 2 move.
  final int? deviceMode;
  final int desiredMode;
  final int openStops;
  final int pinnedStops;
  final bool dutyOpen;

  static const int modeSignificant = 1;
  static const int modeMove = 2;

  bool get everHeard => lastPositionAgeSec != null;

  /// Fresh enough to be called "working": inside the 15-minute Redis TTL with a
  /// little slack for the significant-change cadence.
  bool get isLive =>
      lastPositionAgeSec != null && lastPositionAgeSec! < 20 * 60;

  static TrackingStatus fromJson(Map<String, dynamic> json) {
    final age = json['last_position_age_sec'];
    return TrackingStatus(
      lastPositionAgeSec: age is num ? age.toDouble() : null,
      deviceMode: (json['device_mode'] as num?)?.toInt(),
      desiredMode: (json['desired_mode'] as num?)?.toInt() ?? modeSignificant,
      openStops: (json['open_stops'] as num?)?.toInt() ?? 0,
      pinnedStops: (json['pinned_stops'] as num?)?.toInt() ?? 0,
      dutyOpen: json['duty_open'] == true,
    );
  }
}

class IphoneSetupRepository {
  IphoneSetupRepository(this._dio);

  final Dio _dio;

  Future<OwnTracksSetup> fetchSetup() async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getOwntracksSetup);
      return OwnTracksSetup.fromJson(
        FrappeEnvelope.requireSuccess(
          response,
          endpoint: ApiEndpoints.getOwntracksSetup,
        ),
      );
    } on DioException catch (error) {
      throw FrappeEnvelope.fromDioException(error);
    }
  }

  Future<TrackingStatus> fetchStatus() async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getMyTrackingStatus);
      return TrackingStatus.fromJson(
        FrappeEnvelope.requireSuccess(
          response,
          endpoint: ApiEndpoints.getMyTrackingStatus,
        ),
      );
    } on DioException catch (error) {
      throw FrappeEnvelope.fromDioException(error);
    }
  }
}

final iphoneSetupRepositoryProvider = Provider<IphoneSetupRepository>((ref) {
  return IphoneSetupRepository(ref.watch(dioProvider));
});

final owntracksSetupProvider = FutureProvider<OwnTracksSetup>((ref) {
  return ref.watch(iphoneSetupRepositoryProvider).fetchSetup();
});

final trackingStatusProvider = FutureProvider<TrackingStatus>((ref) {
  return ref.watch(iphoneSetupRepositoryProvider).fetchStatus();
});
