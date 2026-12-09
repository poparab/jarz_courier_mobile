import 'dart:convert';

import 'package:dio/dio.dart';

/// Thrown when the backend answered but said no.
///
/// `jarz_courier` returns `{"success": false, "error": "<english reason>"}`
/// (COURIER_CONTRACTS.md §8). Server strings are **English only** and must never
/// be shown verbatim in an Arabic-first UI — so [reason] is for the log and the
/// UI renders its own localised message.
class ApiFailure implements Exception {
  const ApiFailure(
    this.reason, {
    this.statusCode,
    this.endpoint,
    this.excType,
    this.serverMessage,
  });

  final String reason;
  final int? statusCode;
  final String? endpoint;

  /// Frappe's `exc_type` — the class name of the exception the server raised
  /// (`DeliveryCodeWrong`, `CourierTooFar`, …). Structured refusals are
  /// `ValidationError` subclasses and the class name *is* the error code, so the
  /// UI branches on this and never on the English message.
  final String? excType;

  /// The human message the server attached (`_server_messages`), HTML stripped.
  /// For display only where the server's own wording is the point (a wrong code
  /// says how many attempts remain) — never a branching key.
  final String? serverMessage;

  /// The server refused this on purpose and the courier can act on it, so the
  /// dispatcher hands it straight back to the screen instead of parking it.
  bool get isActionableRefusal =>
      excType != null && actionableExcTypes.contains(excType);

  static const String codeRequired = 'DeliveryCodeRequired';
  static const String codeWrong = 'DeliveryCodeWrong';
  static const String codeLocked = 'DeliveryCodeLocked';
  static const String trackingStale = 'CourierTrackingStale';
  static const String tooFar = 'CourierTooFar';
  static const String locationMismatch = 'CourierLocationMismatch';
  static const String mockLocation = 'CourierMockLocation';

  /// `mark_failed` refused because the server requires a "Failed Attempt" photo
  /// and none has landed for this invoice.
  static const String failedPhotoRequired = 'FailedDeliveryPhotoRequired';

  /// Refusals that a screen can turn into a specific instruction. Anything else
  /// keeps the old behaviour (a 4xx parks as an error in the queue).
  static const Set<String> actionableExcTypes = <String>{
    codeRequired,
    codeWrong,
    codeLocked,
    trackingStale,
    tooFar,
    locationMismatch,
    mockLocation,
    failedPhotoRequired,
  };

  /// A 4xx is the caller's fault and will never succeed on replay; a 5xx or a
  /// dropped connection will. The offline queue branches on exactly this.
  bool get isPermanent =>
      statusCode != null && statusCode! >= 400 && statusCode! < 500;

  /// The login is valid but is not provisioned as a courier.
  ///
  /// Worth its own flag because it is the single most likely first-run failure
  /// and it is not the courier's fault: a courier needs a User, an Employee with
  /// `user_id` pointing at it, a `POS Profile User` row for their branch, AND the
  /// `Jarz Courier` role — four records that must agree. Miss any one and every
  /// courier endpoint returns 403.
  ///
  /// Without this, the screen shows a raw transport error and the courier
  /// concludes the app is broken, when the fix is one role assignment by a
  /// manager.
  bool get isNotProvisioned => statusCode == 403;

  @override
  String toString() =>
      'ApiFailure(${statusCode ?? '-'}, ${endpoint ?? '-'}): $reason';
}

/// Unwraps Frappe's `{"message": …}` transport envelope, then the
/// `{"success": bool, …}` application envelope.
///
/// Both layers are unwrapped in one place because forgetting the inner one is
/// how a `success: false` gets rendered as a successful delivery.
abstract final class FrappeEnvelope {
  /// Strips the `message` wrapper if present.
  static dynamic unwrap(Response<dynamic> response) {
    final data = response.data;
    if (data is Map && data.containsKey('message')) {
      return data['message'];
    }
    return data;
  }

  /// Unwraps and asserts `success == true`.
  ///
  /// A payload with no `success` key is treated as success — some core Frappe
  /// endpoints (`login`, `frappe.auth.get_logged_user`) have no envelope at all.
  static Map<String, dynamic> requireSuccess(
    Response<dynamic> response, {
    String? endpoint,
  }) {
    final payload = unwrap(response);

    if (payload is! Map) {
      // A non-map body from a whitelisted method means something upstream
      // (a proxy, a login redirect) answered instead of the method.
      throw ApiFailure(
        'Unexpected response shape: ${payload.runtimeType}',
        statusCode: response.statusCode,
        endpoint: endpoint ?? response.requestOptions.path,
      );
    }

    final map = Map<String, dynamic>.from(payload);
    if (map.containsKey('success') && map['success'] != true) {
      final excType = map['exc_type']?.toString();
      throw ApiFailure(
        (map['error'] ?? 'Request rejected').toString(),
        statusCode: response.statusCode,
        endpoint: endpoint ?? response.requestOptions.path,
        excType: (excType == null || excType.isEmpty) ? null : excType,
        serverMessage: map['error']?.toString(),
      );
    }
    return map;
  }

  /// Coerces whatever the server put under [key] into a list of maps.
  ///
  /// Tolerant on purpose: a missing key yields an empty list rather than an
  /// exception, so adding a field server-side cannot brick an installed app.
  static List<Map<String, dynamic>> listOf(
    Map<String, dynamic> payload,
    String key,
  ) {
    final raw = payload[key];
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .toList(growable: false);
  }

  /// Pulls the first human message out of Frappe's `_server_messages`: a JSON
  /// string holding a list of JSON strings, each an object with a `message`.
  /// Returns null on any other shape so the caller falls back to something else.
  static String? parseServerMessage(Object? raw) {
    if (raw == null) return null;
    try {
      var decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is List) {
        if (decoded.isEmpty) return null;
        decoded = decoded.first;
      }
      if (decoded is String) {
        try {
          decoded = jsonDecode(decoded);
        } on FormatException {
          // Already plain text.
        }
      }
      final text = decoded is Map ? decoded['message'] : decoded;
      if (text == null) return null;
      final clean = text.toString().replaceAll(RegExp(r'<[^>]*>'), '').trim();
      return clean.isEmpty ? null : clean;
    } on FormatException {
      return null;
    }
  }

  /// Turns a transport-level Dio error into an [ApiFailure] carrying the right
  /// permanence verdict, so the retry decision is made once.
  static ApiFailure fromDioException(DioException error) {
    final status = error.response?.statusCode;

    // Try to surface the backend's own message when it sent one.
    final body = error.response?.data;
    String reason = error.message ?? error.type.name;
    String? excType;
    String? serverMessage;
    if (body is Map) {
      final inner = body['message'];
      final type = body['exc_type'] ?? (inner is Map ? inner['exc_type'] : null);
      if (type != null && type.toString().isNotEmpty) excType = type.toString();
      serverMessage = parseServerMessage(body['_server_messages']);
      if (inner is Map && inner['error'] != null) {
        reason = inner['error'].toString();
        serverMessage ??= reason;
      } else if (body['exception'] != null) {
        reason = body['exception'].toString();
      } else if (body['_server_messages'] != null) {
        reason = body['_server_messages'].toString();
      }
    }

    return ApiFailure(
      reason,
      statusCode: status,
      endpoint: error.requestOptions.path,
      excType: excType,
      serverMessage: serverMessage,
    );
  }
}
