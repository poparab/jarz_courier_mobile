import 'dart:io';

import 'package:dio/dio.dart';

/// Whether a queued attachment is still on disk.
///
/// Sync stat on purpose: one cheap syscall, and the async variant trips
/// `avoid_slow_async_io` for no benefit at this size.
bool attachmentExists(String path) => File(path).existsSync();

Future<MultipartFile> multipartFromPath(String path, String filename) {
  return MultipartFile.fromFile(path, filename: filename);
}
