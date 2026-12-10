/// Centralised `/api/method/…` paths for the courier app.
///
/// Everything the handset calls goes through here so a backend module rename is
/// a one-file change.
///
/// ## Read this before changing a parameter name
///
/// Frappe **silently drops form keys that are not in a whitelisted method's
/// signature** (COURIER_CONTRACTS.md §10a). A mismatch does not raise, it
/// manifests as "nothing ever happens" — the single most expensive class of bug
/// on this boundary. So the payload keys used by the repositories are written to
/// match the `jarz_courier` DocType fieldnames, which are the frozen names:
/// `device_id`, `fcm_token`, `app_version`, `os_version`, `device_model`,
/// `branch`, `vehicle`, `vehicle_plate`, `opening_float`, `closing_cash`,
/// `sales_invoice`, `proof_type`, `recipient_name`, `captured_at`,
/// `request_id`, `latitude`, `longitude`, `accuracy_m`, `is_mocked`, `amount`,
/// `method`, `reference`, `notes`.
///
/// The three delivery transitions are `jarz_pos` services fronted by
/// `jarz_courier.api.run`; their keyword names are frozen in
/// COURIER_CONTRACTS.md §5 (`invoice_id`, `failure_reason`, `collected_amount`,
/// `recipient_name`, `is_mocked`, `request_id`).
library;

abstract final class ApiEndpoints {
  // ── Auth (core Frappe) ────────────────────────────────────────────────
  static const login = '/api/method/login';
  static const logout = '/api/method/logout';
  static const getLoggedUser = '/api/method/frappe.auth.get_logged_user';

  /// Server-driven force-update check. Guest-allowed, so it runs before login.
  /// Lives in `jarz_pos` (the shared release gate), not `jarz_courier`.
  static const getAppRequirement =
      '/api/method/jarz_pos.api.app_release.get_app_requirement';

  // ── C1 Device binding — jarz_courier.api.device ────────────────────────
  static const registerDevice =
      '/api/method/jarz_courier.api.device.register_device';
  static const unbindDevice =
      '/api/method/jarz_courier.api.device.unbind_device';
  static const getMyDevice =
      '/api/method/jarz_courier.api.device.get_my_device';

  // ── C2 Duty — jarz_courier.api.duty ───────────────────────────────────
  static const startDuty = '/api/method/jarz_courier.api.duty.start_duty';
  static const endDuty = '/api/method/jarz_courier.api.duty.end_duty';
  static const getActiveDuty =
      '/api/method/jarz_courier.api.duty.get_active_duty';
  static const getDutySummary =
      '/api/method/jarz_courier.api.duty.get_duty_summary';

  // ── C3/C4 Run sheet — jarz_courier.api.run ────────────────────────────
  static const getMyRun = '/api/method/jarz_courier.api.run.get_my_run';
  static const getStopDetail =
      '/api/method/jarz_courier.api.run.get_stop_detail';
  static const markArrived = '/api/method/jarz_courier.api.run.mark_arrived';
  static const markDelivered =
      '/api/method/jarz_courier.api.run.mark_delivered';
  static const markFailed = '/api/method/jarz_courier.api.run.mark_failed';
  static const startLeg = '/api/method/jarz_courier.api.run.start_leg';
  static const endLeg = '/api/method/jarz_courier.api.run.end_leg';

  /// Failure reasons are seeded server-side (COURIER_CONTRACTS.md §6) and
  /// carry their own Arabic label. **Never hardcode this list in the app** —
  /// the seed set changes without a release.
  static const getFailureReasons =
      '/api/method/jarz_courier.api.run.get_failure_reasons';

  // ── C5 Proof of delivery — jarz_courier.api.pod ───────────────────────
  static const uploadProof = '/api/method/jarz_courier.api.pod.upload_proof';
  static const getProofs = '/api/method/jarz_courier.api.pod.get_proofs';

  // ── C6/C7 Cash + statement — jarz_courier.api.statement ──────────────
  static const getStatement =
      '/api/method/jarz_courier.api.statement.get_statement';
  static const declareDeposit =
      '/api/method/jarz_courier.api.statement.declare_deposit';

  // ── C9 Tracking — jarz_courier.api.tracking (P2, backend pending) ─────
  /// Batch ping flush. Module B7 is P2 and is **not on the backend yet**
  /// (`jarz_courier/api/` currently ships device, duty, run, pod, statement).
  /// The ping buffer therefore degrades to "keep buffering, log the failure"
  /// rather than dropping fixes on the floor — see `PingBuffer`.
  static const ingestPings =
      '/api/method/jarz_courier.api.tracking.ingest_pings';

  // ── iPhone tracking (web build) ─────────────────────────────────────────
  /// Everything OwnTracks needs to point at us, for the signed-in courier —
  /// including an `owntracks:///config?inline=` URL that imports it in one tap.
  static const getOwntracksSetup =
      '/api/method/jarz_courier.api.tracking.get_owntracks_setup';

  /// What the server last heard from this courier's tracker. The only proof a
  /// courier has that OwnTracks is working, since it has no UI of ours.
  static const getMyTrackingStatus =
      '/api/method/jarz_courier.api.tracking.get_my_tracking_status';
}
