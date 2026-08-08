import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/dio_provider.dart';
import '../network/frappe_envelope.dart';
import '../offline/queued_action.dart';

/// Puts one [QueuedAction] on the wire.
///
/// Split out from the sweeper so the retry policy and the transport can be
/// tested independently — the retry policy is where the POS app went wrong, and
/// it should be testable without a socket.
class ActionTransport {
  ActionTransport({required Dio dio, required Dio uploadDio})
      : _dio = dio,
        _uploadDio = uploadDio;

  final Dio _dio;
  final Dio _uploadDio;

  /// Sends [action], throwing [ApiFailure] on rejection.
  ///
  /// `isPermanent` on the thrown failure is what decides park-vs-retry, so it
  /// must be right: a 4xx and a vanished photo file are permanent, everything
  /// else is not.
  Future<Map<String, dynamic>> send(QueuedAction action) async {
    if (action.needsMultipart) {
      return _sendMultipart(action);
    }
    return _sendJson(action);
  }

  Future<Map<String, dynamic>> _sendJson(QueuedAction action) async {
    try {
      final response = await _dio.post<dynamic>(
        action.endpoint,
        data: <String, dynamic>{
          ...action.payload,
          'request_id': action.requestId,
        },
      );
      return FrappeEnvelope.requireSuccess(response, endpoint: action.endpoint);
    } on DioException catch (error) {
      throw FrappeEnvelope.fromDioException(error);
    }
  }

  Future<Map<String, dynamic>> _sendMultipart(QueuedAction action) async {
    final path = action.filePath!;

    // Sync stat on purpose: one cheap syscall, and the async variant trips
    // `avoid_slow_async_io` for no benefit at this size.
    if (!File(path).existsSync()) {
      // The file is gone — storage cleared, or the user wiped app data. Retrying
      // cannot bring it back, so park it now and let a human decide rather than
      // burning three attempts and a backoff window first.
      throw ApiFailure(
        'Attachment missing at $path',
        statusCode: 422,
        endpoint: action.endpoint,
      );
    }

    try {
      final form = FormData.fromMap(<String, dynamic>{
        ...action.payload.map(
          (key, value) => MapEntry(key, value?.toString() ?? ''),
        ),
        'request_id': action.requestId,
        action.fileField: await MultipartFile.fromFile(
          path,
          filename: path.split(Platform.pathSeparator).last,
        ),
      });

      final response = await _uploadDio.post<dynamic>(
        action.endpoint,
        data: form,
      );
      return FrappeEnvelope.requireSuccess(response, endpoint: action.endpoint);
    } on DioException catch (error) {
      throw FrappeEnvelope.fromDioException(error);
    }
  }
}

final actionTransportProvider = Provider<ActionTransport>((ref) {
  return ActionTransport(
    dio: ref.watch(dioProvider),
    uploadDio: ref.watch(uploadDioProvider),
  );
});
