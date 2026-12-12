import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../../core/offline/json_cache.dart';
import '../../../core/offline/queued_action.dart';
import '../../tracking/data/models/location_ping.dart';
import 'models/action_gate.dart';
import 'models/run_route.dart';
import 'models/run_settings.dart';
import 'models/run_stop.dart';

/// C3/C4 — the run sheet and the three delivery transitions.
///
/// Reads are cache-first; writes go through the [ActionDispatcher].
///
/// ## The transition payloads are frozen
///
/// `mark_arrived`, `mark_delivered` and `mark_failed` front the `jarz_pos`
/// services in COURIER_CONTRACTS.md §5, whose keyword names are frozen:
/// `invoice_id`, `latitude`, `longitude`, `accuracy_m`, `collected_amount`,
/// `recipient_name`, `is_mocked`, `failure_reason`, `notes`, `request_id`.
/// Frappe silently drops keys not in a whitelisted method's signature, so a
/// renamed key here does not raise — it makes the field quietly never arrive.
class RunRepository {
  RunRepository({
    required Dio dio,
    required ActionDispatcher dispatcher,
    required JsonCache cache,
  })  : _dio = dio,
        _dispatcher = dispatcher,
        _cache = cache;

  final Dio _dio;
  final ActionDispatcher _dispatcher;
  final JsonCache _cache;

  /// The gate settings from the last successful run fetch. Disabled until the
  /// server says otherwise — including when serving the cached sheet, because a
  /// gate hint computed from stale knowledge is worse than no hint.
  ActionGate lastGate = ActionGate.disabled;

  /// `far_from_pin_m` / `require_failed_photo` from the last successful run fetch.
  /// Defaults (150 m, photo optional) until the server says otherwise.
  RunSettings lastSettings = RunSettings.defaults;

  /// The route block from the last successful run fetch; null when the server
  /// sent none (older server, or its planner failed) and when serving the cache,
  /// because a route computed earlier is not a route for now.
  RouteSummary? lastRoute;

  /// Today's stops, ordered. Falls back to the cache so a courier in a stairwell
  /// still has the address of the door they are standing at.
  Future<List<RunStop>> getMyRun({bool allowCache = true}) async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getMyRun);
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.getMyRun,
      );
      lastGate = ActionGate.fromJson(payload['action_gate']);
      lastSettings = RunSettings.fromPayload(payload);
      lastRoute = RouteSummary.fromJson(payload['route']);
      final raw = FrappeEnvelope.listOf(payload, 'stops');
      final stops = raw.map(RunStop.fromJson).toList()..sort(RunStop.compare);
      await _cache.writeList(
        HiveKeys.runSheet,
        stops.map((s) => s.toJson()).toList(),
      );
      return stops;
    } catch (error) {
      if (!allowCache) rethrow;
      final cached = await _cache.readList(HiveKeys.runSheet);
      if (cached == null) rethrow;
      ErrorReporter.instance.capture(
        source: 'RunRepository.getMyRun',
        summary: 'Serving the cached run sheet',
        error: error,
      );
      lastRoute = null;
      return cached
          .map((json) => RunStop.fromJson(json).withoutEta())
          .toList()
        ..sort(RunStop.compare);
    }
  }

  /// Full detail for one stop. The list payload is already rich enough to work
  /// from, so this is a refresh rather than a prerequisite — the detail screen
  /// renders from the cached list immediately and upgrades when this returns.
  Future<RunStop?> getStopDetail(String invoiceId) async {
    try {
      final response = await _dio.post<dynamic>(
        ApiEndpoints.getStopDetail,
        data: <String, dynamic>{'invoice_id': invoiceId},
      );
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.getStopDetail,
      );
      final raw = payload['stop'];
      if (raw is! Map) return null;
      return RunStop.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  /// Seeded failure reasons, cached indefinitely once fetched.
  ///
  /// Cached because a courier at a door with no signal must still be able to
  /// record *why* a delivery failed — that is the whole point of the reason set.
  /// Fetched because the seed set changes on `after_migrate` without an app
  /// release.
  Future<List<FailureReason>> getFailureReasons() async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getFailureReasons);
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.getFailureReasons,
      );
      final raw = FrappeEnvelope.listOf(payload, 'reasons');
      final reasons = raw.map(FailureReason.fromJson).toList();
      if (reasons.isNotEmpty) {
        await _cache.writeList(
          HiveKeys.failureReasons,
          reasons.map((r) => r.toJson()).toList(),
        );
      }
      return reasons;
    } catch (_) {
      final cached = await _cache.readList(HiveKeys.failureReasons);
      return cached?.map(FailureReason.fromJson).toList() ??
          const <FailureReason>[];
    }
  }

  Future<DispatchResult> markArrived({
    required String invoiceId,
    DeliveryFix? fix,
    String? label,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.markArrived,
      endpoint: ApiEndpoints.markArrived,
      payload: <String, dynamic>{
        'invoice_id': invoiceId,
        ...?fix?.toPayload(),
      },
      label: label ?? invoiceId,
    );
  }

  /// The courier is setting off toward this customer.
  ///
  /// Opens that ONE customer's live map and driver card, and nothing else — no
  /// state change, no outcome. The server closes the courier's other open legs
  /// as part of the same call, so the app never has to end the previous one
  /// first; a courier can be driving to exactly one address at a time.
  Future<DispatchResult> startLeg({
    required String invoiceId,
    String? label,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.startLeg,
      endpoint: ApiEndpoints.startLeg,
      payload: <String, dynamic>{'invoice_id': invoiceId},
      label: label ?? invoiceId,
    );
  }

  /// Stop sharing this drive without delivering — the courier skipped the stop.
  ///
  /// Rarely needed: delivered and failed both close their own leg, and starting
  /// a leg elsewhere closes this one. It exists for the courier who sets off,
  /// changes their mind, and is not yet driving to anybody.
  Future<DispatchResult> endLeg({
    required String invoiceId,
    String? label,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.endLeg,
      endpoint: ApiEndpoints.endLeg,
      payload: <String, dynamic>{'invoice_id': invoiceId},
      label: label ?? invoiceId,
    );
  }

  /// Records the delivery.
  ///
  /// [requestId] is minted by the POD screen so this transition and the proof
  /// upload share one idempotency key — a retried pair can never produce a
  /// delivery with two proofs or a proof with no delivery.
  Future<DispatchResult> markDelivered({
    required String invoiceId,
    required String requestId,
    DeliveryFix? fix,
    double? collectedAmount,
    String? recipientName,
    String? deliveryCode,
    bool customerLocationDiffers = false,
    String? label,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.markDelivered,
      endpoint: ApiEndpoints.markDelivered,
      requestId: requestId,
      payload: <String, dynamic>{
        'invoice_id': invoiceId,
        'collected_amount': ?collectedAmount,
        if (recipientName != null && recipientName.isNotEmpty)
          'recipient_name': recipientName,
        'delivery_code': ?deliveryCode,
        // Rides the same queued call, so an offline delivery replays it too.
        if (customerLocationDiffers) 'customer_location_differs': true,
        ...?fix?.toPayload(),
      },
      label: label ?? invoiceId,
    );
  }

  /// Records a failed attempt.
  ///
  /// [failureReason] is a `Delivery Failure Reason` **name**, resolved
  /// server-side. This does **not** change the invoice state — a failed stop stays
  /// `Out for Delivery` with a reason and a bumped attempt count.
  Future<DispatchResult> markFailed({
    required String invoiceId,
    required String failureReason,
    DeliveryFix? fix,
    String? notes,
    String? label,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.markFailed,
      endpoint: ApiEndpoints.markFailed,
      payload: <String, dynamic>{
        'invoice_id': invoiceId,
        'failure_reason': failureReason,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        ...?fix?.toPayload(),
      },
      label: label ?? invoiceId,
    );
  }
}

final runRepositoryProvider = Provider<RunRepository>((ref) {
  return RunRepository(
    dio: ref.watch(dioProvider),
    dispatcher: ref.watch(actionDispatcherProvider),
    cache: ref.watch(runCacheProvider),
  );
});
