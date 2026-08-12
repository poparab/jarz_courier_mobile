import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pod_capture_service_api.dart';
import 'pod_capture_service_native.dart'
    if (dart.library.html) 'pod_capture_service_web.dart';

export 'pod_capture_service_api.dart';

/// Proof capture, resolved for whichever target this build is for.
final podCaptureServiceProvider = Provider<PodCaptureService>((ref) {
  return createPodCaptureService();
});
