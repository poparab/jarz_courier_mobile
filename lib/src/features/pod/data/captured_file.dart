import 'package:flutter/foundation.dart';

/// A proof artefact that is ready to be queued for upload.
///
/// Carries **either** a filesystem path or the bytes themselves, never both, and
/// which one depends on the platform:
///
/// * Native stores a path. That is deliberate and documented in
///   `pod_capture_service_native.dart`: a Hive record holding a base64 image is
///   re-encoded on every queue read, and three pending proofs would make the
///   pending list slow to open.
/// * Web has no filesystem. `image_picker_for_web` hands back an `XFile` whose
///   `path` is a `blob:` URL — a handle into the page that this app cannot read
///   back with `dart:io` and that dies with the tab. So the bytes travel in the
///   record.
///
/// Keeping one type for both is what lets the screens, the repository and the
/// queue stay platform-agnostic.
@immutable
class CapturedFile {
  const CapturedFile({required this.bytes, this.path, this.data})
      : assert(path != null || data != null,
            'a proof must be reachable either by path or by value');

  /// Filesystem path. Null on web.
  final String? path;

  /// The content itself. Null on native, where [path] is authoritative.
  final Uint8List? data;

  /// Size in bytes. Named for backwards compatibility with the original model,
  /// where this was the only "bytes" there was.
  final int bytes;

  int get kilobytes => (bytes / 1024).round();
}
