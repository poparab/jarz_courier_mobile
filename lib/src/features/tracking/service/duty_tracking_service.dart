import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'duty_tracking_service_api.dart';
import 'duty_tracking_service_native.dart'
    if (dart.library.html) 'duty_tracking_service_web.dart';

export 'duty_tracking_service_api.dart';

/// The tracking service, resolved for whichever target this build is for.
///
/// Every caller imports this file and gets the interface; only the two
/// implementation files know which platform they are. `flutter_foreground_task`
/// is reachable from exactly one of them, which is what keeps its `dart:isolate`
/// dependency out of the web build.
// The web implementation reports positions through the app's own ping buffer and
// uplink while the tab is in the foreground, so the factory takes the container.
// Native ignores the argument: its work happens in the service isolate.
final dutyTrackingServiceProvider =
    Provider<DutyTrackingService>(createDutyTrackingService);
