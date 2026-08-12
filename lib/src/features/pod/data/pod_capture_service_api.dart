import 'package:flutter/foundation.dart';

import 'captured_file.dart';

export 'captured_file.dart';

/// Camera and signature capture.
///
/// Split behind an interface because persistence differs by platform while the
/// *policy* — downscale to 1280, JPEG quality 55, strip EXIF — does not, and the
/// policy is the part with a reason behind it.
abstract interface class PodCaptureService {
  /// Opens the camera and returns a compressed JPEG, or null if cancelled.
  Future<CapturedFile?> capturePhoto();

  /// Persists signature PNG bytes.
  Future<CapturedFile?> storeSignature(Uint8List pngBytes);

  /// Drops a proof artefact once the server has it.
  Future<void> discard(CapturedFile? file);
}

/// Long edge, in pixels. 1280 keeps a doorway and a house number legible.
const int podMaxDimension = 1280;

/// JPEG quality. 55 is visibly lossy on a large screen and completely adequate
/// for the purpose at hand.
const int podJpegQuality = 55;

/// Anything above this after compression is suspicious; log it so a bad camera or
/// a huge panorama shows up in diagnostics rather than as a stuck queue.
const int podWarnAboveBytes = 400 * 1024;
