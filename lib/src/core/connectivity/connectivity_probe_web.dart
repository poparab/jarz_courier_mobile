/// Web probe: always reports online, and that is the right answer here.
///
/// There is no `dart:io` in a browser, and the alternatives are worse than a
/// constant:
///
/// * `navigator.onLine` (via `dart:html`) only says whether a network interface
///   exists, which is the exact distinction the native probe exists to avoid —
///   and `dart:html` is deprecated, which would fail `flutter analyze` on this
///   repo's strict settings.
/// * A real fetch would duplicate what every Dio call already does. The browser
///   surfaces unreachability as a failed request, and the offline queue already
///   treats a transport failure as "retry later".
///
/// Reporting `true` therefore fails in the safe direction: the queue attempts a
/// flush, the attempt fails, and the entry is retried. Reporting `false` wrongly
/// would park work that could have been delivered.
Future<bool> probeConnectivity() async => true;
