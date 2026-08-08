import 'package:dio/dio.dart';

/// Thrown when the backend answered but said no.
///
/// `jarz_courier` returns `{"success": false, "error": "<english reason>"}`
/// (COURIER_CONTRACTS.md §8). Server strings are **English only** and must never
/// be shown verbatim in an Arabic-first UI — so [reason] is for the log and the
/// UI renders its own localised message.
class ApiFailure implements Exception {
  const ApiFailure(this.reason, {this.statusCode, this.endpoint});

  final String reason;
  final int? statusCode;
  final String? endpoint;

  /// A 4xx is the caller's fault and will never succeed on replay; a 5xx or a
  /// dropped connection will. The offline queue branches on exactly this.
  bool get isPermanent =>
      statusCode != null && statusCode! >= 400 && statusCode! < 500;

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
      throw ApiFailure(
        (map['error'] ?? 'Request rejected').toString(),
        statusCode: response.statusCode,
        endpoint: endpoint ?? response.requestOptions.path,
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

  /// Turns a transport-level Dio error into an [ApiFailure] carrying the right
  /// permanence verdict, so the retry decision is made once.
  static ApiFailure fromDioException(DioException error) {
    final status = error.response?.statusCode;

    // Try to surface the backend's own message when it sent one.
    final body = error.response?.data;
    String reason = error.message ?? error.type.name;
    if (body is Map) {
      final inner = body['message'];
      if (inner is Map && inner['error'] != null) {
        reason = inner['error'].toString();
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
    );
  }
}
