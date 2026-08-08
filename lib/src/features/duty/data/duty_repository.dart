import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../../core/offline/json_cache.dart';
import '../../../core/offline/queued_action.dart';
import 'models/duty_session.dart';

/// C2 — duty lifecycle over `jarz_courier.api.duty`.
///
/// Start and end go through the [ActionDispatcher] like every other write, so a
/// courier can end a shift in a basement and have it land later. The *local* view
/// of duty state flips immediately either way — refusing to let someone stop
/// working because the server is unreachable would be absurd.
class DutyRepository {
  DutyRepository({
    required Dio dio,
    required ActionDispatcher dispatcher,
    required JsonCache cache,
  })  : _dio = dio,
        _dispatcher = dispatcher,
        _cache = cache;

  final Dio _dio;
  final ActionDispatcher _dispatcher;
  final JsonCache _cache;

  /// The open duty session, or null. Falls back to the cached copy so the run
  /// sheet is reachable offline.
  Future<DutySession?> activeDuty() async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getActiveDuty);
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.getActiveDuty,
      );

      final raw = payload['duty'];
      if (raw is! Map) {
        await _cache.delete(HiveKeys.activeDuty);
        return null;
      }

      final duty = DutySession.fromJson(Map<String, dynamic>.from(raw));
      await _cache.writeMap(HiveKeys.activeDuty, duty.toJson());
      return duty;
    } on DioException catch (_) {
      return _cachedDuty();
    } on ApiFailure catch (_) {
      return _cachedDuty();
    }
  }

  Future<DutySession?> _cachedDuty() async {
    final cached = await _cache.readMap(HiveKeys.activeDuty);
    if (cached == null) return null;
    final duty = DutySession.fromJson(cached);
    return duty.isOpen ? duty : null;
  }

  Future<DispatchResult> startDuty({
    required String branch,
    String? vehicle,
    String? vehiclePlate,
    double openingFloat = 0,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.startDuty,
      endpoint: ApiEndpoints.startDuty,
      payload: <String, dynamic>{
        'branch': branch,
        if (vehicle != null && vehicle.isNotEmpty) 'vehicle': vehicle,
        if (vehiclePlate != null && vehiclePlate.isNotEmpty)
          'vehicle_plate': vehiclePlate,
        'opening_float': openingFloat,
      },
      label: branch,
    );
  }

  Future<DispatchResult> endDuty({
    required String dutyName,
    double? closingCash,
    String? notes,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.endDuty,
      endpoint: ApiEndpoints.endDuty,
      payload: <String, dynamic>{
        'duty': dutyName,
        'closing_cash': ?closingCash,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
      label: dutyName,
    );
  }

  /// Reconciliation figures for the close-shift screen. Read-only, and there is
  /// no offline fallback on purpose: showing a stale cash total at hand-over time
  /// is how a courier ends up short.
  Future<DutySummary?> summary(String dutyName) async {
    try {
      final response = await _dio.post<dynamic>(
        ApiEndpoints.getDutySummary,
        data: <String, dynamic>{'duty': dutyName},
      );
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.getDutySummary,
      );
      final raw = payload['summary'];
      return DutySummary.fromJson(
        raw is Map ? Map<String, dynamic>.from(raw) : payload,
      );
    } catch (_) {
      return null;
    }
  }
}

final dutyRepositoryProvider = Provider<DutyRepository>((ref) {
  return DutyRepository(
    dio: ref.watch(dioProvider),
    dispatcher: ref.watch(actionDispatcherProvider),
    cache: ref.watch(runCacheProvider),
  );
});
