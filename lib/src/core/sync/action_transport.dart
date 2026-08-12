import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/dio_provider.dart';
import '../network/frappe_envelope.dart';
import '../offline/queued_action.dart';
import 'attachment_source.dart';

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

  /// The attachment itself, from wherever this platform keeps it.
  ///
  /// Native queues a path — a Hive record holding a base64 image would be
  /// re-encoded on every queue read. Web has no filesystem, so the bytes travel in
  /// the record; there is no third option there.
  Future<MultipartFile> _attachmentPart(QueuedAction action) async {
    final bytes = action.fileBytes;
    if (bytes != null) {
      return MultipartFile.fromBytes(bytes, filename: action.attachmentName);
    }

    final path = action.filePath!;
    if (!attachmentExists(path)) {
      // The file is gone — storage cleared, or the user wiped app data. Retrying
      // cannot bring it back, so park it now and let a human decide rather than
      // burning three attempts and a backoff window first.
      throw ApiFailure(
        'Attachment missing at $path',
        statusCode: 422,
        endpoint: action.endpoint,
      );
    }
    return multipartFromPath(path, action.attachmentName);
  }

  Future<Map<String, dynamic>> _sendMultipart(QueuedAction action) async {
    final part = await _attachmentPart(action);

    try {
      final form = FormData.fromMap(<String, dynamic>{
        ...action.payload.map(
          (key, value) => MapEntry(key, value?.toString() ?? ''),
        ),
        'request_id': action.requestId,
        action.fileField: part,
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
