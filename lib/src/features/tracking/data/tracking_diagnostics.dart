/// Platform-resolved re-export of [TrackingDiagnostics].
///
/// A pure export facade so every call site keeps `TrackingDiagnostics.x()`
/// unchanged — there are eleven of them across three files and none of them care
/// which store is underneath.
///
/// The native implementation is **not** ported to Hive, despite Hive being the
/// obvious "works on both" answer. Its own docstring says why: the foreground
/// service runs in a separate isolate, a Hive box cannot be open twice, and the
/// `FlutterForegroundTask` store is SharedPreferences-backed with a `reload()` on
/// every read — which is exactly what makes it safe in both directions. Swapping
/// it would trade a web compile error for an Android data-loss bug, which is a
/// bad trade in a codebase whose hard constraint is "Android must keep working".
///
/// The web build has no second isolate, so the constraint it was designed around
/// simply does not exist there.
library;

export 'tracking_diagnostics_native.dart'
    if (dart.library.html) 'tracking_diagnostics_web.dart';
