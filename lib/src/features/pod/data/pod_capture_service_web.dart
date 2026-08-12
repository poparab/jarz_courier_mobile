import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/diagnostics/error_reporter.dart';
import 'pod_capture_service_api.dart';

/// Browser implementation of proof capture.
///
/// Same compression policy as native — downscale to [podMaxDimension], JPEG
/// [podJpegQuality], strip EXIF — for the same reasons. A courier on EDGE does not
/// get a faster connection because they happen to be using Safari, and a 4 MB
/// doorstep photo is fifteen minutes of upload either way.
///
/// Two things differ, both forced by the platform:
///
/// * **Bytes, not paths.** `image_picker_for_web` returns an `XFile` whose `path`
///   is a `blob:` URL: a handle into the page, unreadable by `dart:io`, and dead
///   as soon as the tab closes. Persisting it would produce a queue entry that
///   looks valid and can never be uploaded.
/// * **`compressWithList`, not `compressAndGetFile`.** The file-based API needs a
///   filesystem. The list-based one is the same encoder — `flutter_image_compress`
///   ships a real web implementation, so this is not a stub.
///
/// On iOS Safari the camera arrives through `<input type="file" capture>`, which
/// opens the camera directly. It cannot be forced to the rear lens the way
/// [CameraDevice.rear] can natively; the courier picks.
class WebPodCaptureService implements PodCaptureService {
  WebPodCaptureService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<CapturedFile?> capturePhoto() async {
    try {
      final shot = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 2048,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (shot == null) return null;

      final original = await shot.readAsBytes();
      return _compress(original);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'WebPodCaptureService.capturePhoto',
        summary: 'Camera capture failed',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<CapturedFile?> _compress(Uint8List original) async {
    try {
      final compressed = await FlutterImageCompress.compressWithList(
        original,
        minWidth: podMaxDimension,
        minHeight: podMaxDimension,
        quality: podJpegQuality,
        keepExif: false,
        format: CompressFormat.jpeg,
      );

      // An encoder that returns nothing must not lose the proof. A big upload is a
      // slow success; a dropped photo is a delivery with no evidence.
      final bytes = compressed.isEmpty ? original : compressed;
      _warnIfLarge(bytes.length);
      return CapturedFile(data: bytes, bytes: bytes.length);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'WebPodCaptureService._compress',
        summary: 'Compression failed; keeping the original image',
        error: error,
        stackTrace: stackTrace,
      );
      _warnIfLarge(original.length);
      return CapturedFile(data: original, bytes: original.length);
    }
  }

  @override
  Future<CapturedFile?> storeSignature(Uint8List pngBytes) async {
    // Already bytes, and already small — a signature PNG is a few KB. Nothing to
    // compress and nowhere to write it.
    return CapturedFile(data: pngBytes, bytes: pngBytes.length);
  }

  @override
  Future<void> discard(CapturedFile? file) async {
    // Nothing to delete: the bytes are garbage-collected with the queue entry.
  }

  void _warnIfLarge(int bytes) {
    if (bytes <= podWarnAboveBytes) return;
    ErrorReporter.instance.capture(
      source: 'WebPodCaptureService',
      summary: 'Proof file is ${(bytes / 1024).round()}KB after compression',
      details: <String, Object?>{'bytes': bytes},
    );
  }
}

PodCaptureService createPodCaptureService() => WebPodCaptureService();
