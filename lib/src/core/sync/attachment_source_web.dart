import 'package:dio/dio.dart';

/// There is no filesystem in a browser, so a path-backed attachment cannot exist.
///
/// Reachable only if a queue entry written by a native build were replayed in a
/// web build — which cannot happen, because the queue is per-device storage and
/// the two never share one. Returning `false` makes the caller park such an entry
/// as permanently un-uploadable rather than retrying it forever, which is the same
/// verdict native reaches for a file that has been deleted.
bool attachmentExists(String path) => false;

Future<MultipartFile> multipartFromPath(String path, String filename) {
  throw UnsupportedError(
    'A web build has no filesystem; proofs travel as bytes. '
    'Reaching this means a QueuedAction carried a path instead of fileBytes.',
  );
}
