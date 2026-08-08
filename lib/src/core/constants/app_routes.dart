/// Centralised GoRouter path constants.
///
/// The route set is deliberately shallow. A courier navigates with a thumb, at
/// arm's length, sometimes through a helmet visor — every extra level of nesting
/// is a wrong tap.
abstract final class AppRoutes {
  static const splash = '/';
  static const consent = '/consent';
  static const login = '/login';

  /// Duty gate. Nothing else is reachable until a duty session is open.
  static const dutyStart = '/duty/start';
  static const dutyEnd = '/duty/end';

  static const runSheet = '/run';

  /// Stop detail. `:id` is the Sales Invoice name.
  static const stopDetailPattern = '/run/:id';
  static String stopDetail(String invoiceId) => '/run/$invoiceId';

  /// POD capture for one stop.
  static const podCapturePattern = '/run/:id/pod';
  static String podCapture(String invoiceId) => '/run/$invoiceId/pod';

  static const cash = '/cash';
  static const declareDeposit = '/cash/declare';
  static const account = '/account';
  static const trackingHealth = '/health';
  static const settings = '/settings';
}
