import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/diagnostics/error_reporter.dart';

/// A file that is ready to be queued for upload.
@immutable
class CapturedFile {
  const CapturedFile({required this.path, required this.bytes});

  final String path;
  final int bytes;

  int get kilobytes => (bytes / 1024).round();
}

/// Camera and signature capture, with compression that happens **before** the file
/// ever reaches the upload queue.
///
/// ## Why the compression is this aggressive
///
/// A modern budget Android camera produces a 3–5 MB JPEG. On EDGE (~30 kbps
/// effective) that is fifteen minutes of upload for one door. A courier with
/// fifteen stops would end the shift with a queue they cannot drain and a phone
/// that has been holding the radio open all day.
///
/// So the photo is downscaled to [maxDimension] and re-encoded at [jpegQuality]
/// before it is stored — typically 80–150 KB. That is more than enough to show a
/// parcel on a doorstep, which is the entire evidentiary purpose. Compressing at
/// capture time also means the *stored* file is small, so a queue that sits
/// overnight does not fill the device.
///
/// `image_picker`'s own `maxWidth`/`imageQuality` is not relied on: it is
/// inconsistent across OEM camera apps, and several return the original untouched.
class PodCaptureService {
  PodCaptureService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Long edge, in pixels. 1280 keeps a doorway and a house number legible.
  static const int maxDimension = 1280;

  /// JPEG quality. 55 is visibly lossy on a large screen and completely adequate
  /// for the purpose at hand.
  static const int jpegQuality = 55;

  /// Anything above this after compression is suspicious; log it so a bad camera
  /// or a huge panorama shows up in diagnostics rather than as a stuck queue.
  static const int warnAboveBytes = 400 * 1024;

  /// Opens the camera and returns a compressed JPEG, or null if cancelled.
  Future<CapturedFile?> capturePhoto() async {
    try {
      final shot = await _picker.pickImage(
        source: ImageSource.camera,
        // Ask the platform for a smaller image too — belt and braces, since some
        // OEM camera apps honour it and it reduces peak memory before compression.
        maxWidth: 2048,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (shot == null) return null;

      return await _compressToCache(shot.path);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'PodCaptureService.capturePhoto',
        summary: 'Camera capture failed',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<CapturedFile?> _compressToCache(String sourcePath) async {
    final target = await _targetPath('pod', 'jpg');

    try {
      final result = await FlutterImageCompress.compressAndGetFile(
        sourcePath,
        target,
        minWidth: maxDimension,
        minHeight: maxDimension,
        quality: jpegQuality,
        // Strip EXIF: it carries the camera's own GPS tag, which is a *different*
        // and less trustworthy fix than the one captured deliberately at delivery,
        // and it needlessly bloats the file.
        keepExif: false,
        format: CompressFormat.jpeg,
      );

      if (result == null) {
        return _fallbackCopy(sourcePath, target);
      }

      final bytes = await File(result.path).length();
      _warnIfLarge(bytes);
      return CapturedFile(path: result.path, bytes: bytes);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'PodCaptureService._compressToCache',
        summary: 'Compression failed; falling back to the original file',
        error: error,
        stackTrace: stackTrace,
      );
      return _fallbackCopy(sourcePath, target);
    }
  }

  /// If compression fails, ship the original rather than losing the proof. A big
  /// upload is a slow success; a dropped photo is a delivery with no evidence.
  Future<CapturedFile?> _fallbackCopy(String sourcePath, String target) async {
    try {
      final copied = await File(sourcePath).copy(target);
      final bytes = await copied.length();
      _warnIfLarge(bytes);
      return CapturedFile(path: copied.path, bytes: bytes);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'PodCaptureService._fallbackCopy',
        summary: 'Could not store the captured photo',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Writes signature PNG bytes to a file so the queue holds a path, not bytes.
  ///
  /// Paths rather than blobs throughout: a Hive record holding a base64 image is
  /// re-encoded on every queue read, and three of them would make the pending list
  /// slow to open.
  Future<CapturedFile?> storeSignature(Uint8List pngBytes) async {
    try {
      final target = await _targetPath('sig', 'png');
      final file = await File(target).writeAsBytes(pngBytes, flush: true);
      return CapturedFile(path: file.path, bytes: pngBytes.length);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'PodCaptureService.storeSignature',
        summary: 'Could not store the signature',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Application *support*, not cache: Android reclaims the cache directory under
  /// memory pressure, and a queued proof whose file has been evicted is
  /// unrecoverable. `ActionTransport` treats a missing file as permanent for
  /// exactly that reason, so it must not be easy to lose.
  Future<String> _targetPath(String prefix, String extension) async {
    final dir = await getApplicationSupportDirectory();
    final proofs = Directory('${dir.path}${Platform.pathSeparator}proofs');
    if (!proofs.existsSync()) {
      await proofs.create(recursive: true);
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return '${proofs.path}${Platform.pathSeparator}$prefix-$stamp.$extension';
  }

  void _warnIfLarge(int bytes) {
    if (bytes <= warnAboveBytes) return;
    ErrorReporter.instance.capture(
      source: 'PodCaptureService',
      summary: 'Proof file is ${(bytes / 1024).round()}KB after compression',
      details: <String, Object?>{'bytes': bytes},
    );
  }

  /// Deletes a proof file once the server has it. Called after a successful
  /// upload; failing to do this leaves a courier's phone filling up over months.
  Future<void> discard(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    } catch (_) {
      // Not worth surfacing: the OS will reclaim it eventually.
    }
  }
}

final podCaptureServiceProvider =
    Provider<PodCaptureService>((ref) => PodCaptureService());
