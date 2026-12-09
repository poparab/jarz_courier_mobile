import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../../core/offline/queued_action.dart';
import '../../tracking/data/models/location_ping.dart';
import 'captured_file.dart';

/// Which kind of evidence a proof carries. Mirrors
/// `Delivery Proof.proof_type` (`Photo` / `Signature` / `OTP` / `Failed Attempt`).
enum ProofType {
  photo('Photo'),
  signature('Signature'),
  otp('OTP'),

  /// A failed delivery's photo. Never evidence that anything was delivered —
  /// the server ignores it everywhere a delivery proof is read.
  failedAttempt('Failed Attempt');

  const ProofType(this.wireName);

  final String wireName;
}

/// C5 — proof-of-delivery upload.
///
/// ## Every proof is queued, never sent directly
///
/// The upload is the single largest payload the app produces and the one most
/// likely to fail at a doorstep. So it goes into the same durable queue as
/// everything else and inherits the same retry policy
/// (3 attempts, backoff, then parked for a human) — which is precisely the
/// semantic the POS app's `markAttemptFailed` was written for and never actually
/// used.
///
/// ## `request_id` is shared with the delivery transition
///
/// The POD screen mints one id and passes it to both `upload_proof` and
/// `mark_delivered`. `Delivery Proof.request_id` is `unique` at the DB level, so a
/// retried upload can never create a second proof — and because the same key
/// guards the transition, a retried pair can never produce a delivery with two
/// proofs or a proof with no delivery.
class PodRepository {
  PodRepository({required ActionDispatcher dispatcher})
      : _dispatcher = dispatcher;

  final ActionDispatcher _dispatcher;

  /// Queues a proof for upload.
  ///
  /// [capturedAt] is the moment the courier captured it on the handset, **not** the
  /// moment it uploads. `Delivery Proof.captured_at` is explicitly documented as
  /// the former, and the two differ by hours for anything queued offline — using
  /// the upload time would make every delayed proof look like it was faked later.
  Future<DispatchResult> uploadProof({
    required String invoiceId,
    required String requestId,
    required ProofType proofType,
    required DateTime capturedAt,
    CapturedFile? file,
    String? recipientName,
    String? otp,
    String? notes,
    DeliveryFix? fix,
    String? label,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.uploadProof,
      endpoint: ApiEndpoints.uploadProof,
      requestId: requestId,
      // Path on native, bytes on web — the model carries whichever this platform
      // produced, so nothing above here needs a platform branch.
      filePath: file?.path,
      fileBytes: file?.data,
      // `Delivery Proof.file` is the Attach field the server writes.
      fileField: 'file',
      payload: <String, dynamic>{
        'sales_invoice': invoiceId,
        'proof_type': proofType.wireName,
        'captured_at': capturedAt.toIso8601String(),
        if (recipientName != null && recipientName.isNotEmpty)
          'recipient_name': recipientName,
        if (otp != null && otp.isNotEmpty) 'otp': otp,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        ...?fix?.toPayload(),
      },
      label: label ?? invoiceId,
    );
  }
}

final podRepositoryProvider = Provider<PodRepository>((ref) {
  return PodRepository(dispatcher: ref.watch(actionDispatcherProvider));
});
