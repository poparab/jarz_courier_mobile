/// Platform-resolved access to a path-backed attachment.
///
/// `dart:io` is reachable from `action_transport.dart`, which every queued action
/// goes through — so without this seam the entire offline queue would be
/// native-only.
library;

export 'attachment_source_native.dart'
    if (dart.library.html) 'attachment_source_web.dart';
