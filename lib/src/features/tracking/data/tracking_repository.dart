import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/timing_config.dart';
import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/network/app_identity_interceptor.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/session/session_manager.dart';
import 'ping_buffer.dart';
import 'tracking_diagnostics.dart';

/// Batch-flushes the ping buffer to `ingest_pings`.
///
/// ## Built to run in the foreground-service isolate
///
/// It takes no Riverpod `Ref` and reads no Hive box — it constructs its own Dio
/// from bootstrap values in [TrackingDiagnostics] and reads the session id from
/// secure storage (a platform channel, which the task isolate does have). That is
/// why it looks less wired-up than the other repositories.
///
/// ## The backend endpoint does not exist yet
///
/// Module B7 is P2, and `jarz_courier/api/` currently ships only device, duty,
/// run, pod and statement. A flush therefore 404s until it lands. Handled
/// deliberately: **a failed flush never commits its batch**, so fixes accumulate
/// (bounded by [PingBuffer]) and start flowing the moment the endpoint appears.
/// The failure is *recorded*, not swallowed — a bare catch-and-continue on this
/// project once hid a real bug for a month.
class TrackingRepository {
  TrackingRepository({
    required PingBuffer buffer,
    SessionManager? sessionManager,
    Dio? dio,
  })  : _buffer = buffer,
        _sessionManager = sessionManager ?? SessionManager(),
        _injectedDio = dio;

  final PingBuffer _buffer;
  final SessionManager _sessionManager;
  final Dio? _injectedDio;

  Dio? _dio;

  Future<Dio?> _resolveDio() async {
    if (_injectedDio != null) return _injectedDio;
    final existing = _dio;
    if (existing != null) return existing;

    final baseUrl = await TrackingDiagnostics.readBaseUrl();
    if (baseUrl.isEmpty) {
      // No bootstrap means the service was started without the UI writing config
      // — a bug, not a network condition, so say so loudly.
      ErrorReporter.instance.capture(
        source: 'TrackingRepository',
        summary: 'No base URL in task data; ping flush cannot run',
      );
      return null;
    }

    final site = await TrackingDiagnostics.readSiteName();
    final sid = await _sessionManager.getSessionId();

    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: NetworkTimeouts.httpConnect,
        receiveTimeout: NetworkTimeouts.httpReceive,
        sendTimeout: NetworkTimeouts.httpSend,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (site.isNotEmpty) 'X-Frappe-Site-Name': site,
          if (sid != null && sid.isNotEmpty) 'Cookie': 'sid=$sid',
        },
      ),
    );
    dio.interceptors.add(AppIdentityInterceptor());
    _dio = dio;
    return dio;
  }

  /// Flushes at most one batch. Returns the number of buffered lines cleared.
  ///
  /// One batch per call rather than a drain loop: a courier emerging from a dead
  /// zone with 1,500 buffered fixes must not hold the radio open for a minute. The
  /// periodic flush drains it over a few ticks.
  Future<int> flushOnce({String? dutyName}) async {
    final duty = dutyName ?? await TrackingDiagnostics.readDutyName();
    if (duty.isEmpty) return 0;

    final batch = await _buffer.takeBatch();
    if (batch.isEmpty) return 0;

    final dio = await _resolveDio();
    if (dio == null) return 0;

    try {
      final response = await dio.post<dynamic>(
        ApiEndpoints.ingestPings,
        data: <String, dynamic>{
          'duty': duty,
          'pings': batch.pings.map((p) => p.toJson()).toList(),
        },
      );
      FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.ingestPings,
      );

      await _buffer.commit(batch);
      await TrackingDiagnostics.recordFlushSuccess(
        depth: await _buffer.depth(),
      );
      return batch.consumed;
    } on DioException catch (error) {
      await _recordFailure(FrappeEnvelope.fromDioException(error).reason);
      return 0;
    } on ApiFailure catch (failure) {
      await _recordFailure(failure.reason);
      return 0;
    }
  }

  Future<void> _recordFailure(String reason) async {
    ErrorReporter.instance.capture(
      source: 'TrackingRepository.flushOnce',
      summary: 'Ping flush rejected; batch kept for retry',
      error: reason,
    );
    await TrackingDiagnostics.recordFlushFailure(
      reason,
      depth: await _buffer.depth(),
    );
  }
}

final trackingRepositoryProvider = Provider<TrackingRepository>((ref) {
  return TrackingRepository(buffer: ref.watch(pingBufferProvider));
});
