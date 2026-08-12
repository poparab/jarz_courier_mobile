/// Platform-resolved preview for a captured proof.
///
/// Exists because `Image.file` needs `dart:io` and `Image.memory` needs the bytes,
/// and which one is available is exactly the difference between the two builds.
library;

export 'proof_image_native.dart'
    if (dart.library.html) 'proof_image_web.dart';
