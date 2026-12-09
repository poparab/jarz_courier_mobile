import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:signature/signature.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/geo/pin_distance.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../../run/presentation/action_refusal.dart';
import '../../run/state/run_notifier.dart';
import '../../tracking/data/foreground_location.dart';
import '../../tracking/data/models/location_ping.dart';
import '../data/pod_capture_service.dart';
import '../data/pod_repository.dart';
import 'widgets/delivery_code_sheet.dart';
import 'widgets/proof_image.dart';

/// C5 — proof of delivery.
///
/// ## The GPS capture is the point of this screen
///
/// A photo and a signature prove *that* a delivery happened; the business already
/// has other ways to establish that. The coordinates captured here are the only
/// record of **where the customer's door actually is**, and every future order to
/// that address gets faster because of them (COURIER_APP_SPEC.md A4/B5). So the fix
/// is taken as soon as the screen opens — while the courier is standing still at
/// the door, before they fumble with the camera — and re-taken on demand.
///
/// It is still **best effort**. A courier in a stairwell must be able to complete
/// the delivery; a lost pin costs one data point, a blocked delivery costs an
/// order.
class PodCaptureScreen extends ConsumerStatefulWidget {
  const PodCaptureScreen({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  ConsumerState<PodCaptureScreen> createState() => _PodCaptureScreenState();
}

class _PodCaptureScreenState extends ConsumerState<PodCaptureScreen> {
  late final SignatureController _signature = SignatureController(
    penStrokeWidth: 4,
    penColor: CourierTheme.ink,
    exportBackgroundColor: Colors.white,
  );
  final _recipientController = TextEditingController();
  final _otpController = TextEditingController();
  final _collectedController = TextEditingController();

  /// Minted once, here, and shared by the proof upload and the delivery
  /// transition. Regenerating it on retry would defeat the whole idempotency
  /// contract.
  late final String _requestId =
      ref.read(actionDispatcherProvider).newRequestId();

  CapturedFile? _photo;
  DeliveryFix? _fix;
  bool _capturingFix = true;
  bool _submitting = false;

  /// "The customer is somewhere else" — set by the far-from-pin sheet or the
  /// always-available link. Only ever a flag on mark_delivered; never blocks.
  bool _customerLocationDiffers = false;

  /// The far-from-pin question is asked once per screen, not on every retry.
  bool _askedFarFromPin = false;

  /// The proof upload, kept so a refused delivery that is retried does not
  /// upload the photo a second time.
  DispatchResult? _podResult;

  @override
  void initState() {
    super.initState();
    _captureFix();
    _prefillCollected();
  }

  @override
  void dispose() {
    _signature.dispose();
    _recipientController.dispose();
    _otpController.dispose();
    _collectedController.dispose();
    super.dispose();
  }

  void _prefillCollected() {
    final stop = ref.read(stopProvider(widget.invoiceId));
    if (stop == null || stop.isPaid) return;
    // Prefilled with what the server says is due, so the common case is one tap.
    // Editable, because a courier does sometimes come back with less and the
    // discrepancy must be recorded rather than hidden.
    _collectedController.text = stop.amountToCollect % 1 == 0
        ? stop.amountToCollect.toStringAsFixed(0)
        : stop.amountToCollect.toStringAsFixed(2);
  }

  Future<void> _captureFix() async {
    setState(() => _capturingFix = true);
    final fix = await ref.read(foregroundLocationServiceProvider).capture();
    if (!mounted) return;
    setState(() {
      _fix = fix;
      _capturingFix = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final stop = ref.watch(stopProvider(widget.invoiceId));

    if (stop == null) {
      return Scaffold(
        appBar: brandAppBar(title: Text(strings.podTitle)),
        body: EmptyView(title: strings.runEmpty),
      );
    }

    return Scaffold(
      appBar: brandAppBar(title: Text(strings.podTitle)),
      body: Column(
        children: <Widget>[
          const SyncStatusBar(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                Text(
                  stop.customerName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),

                _LocationBlock(
                  fix: _fix,
                  capturing: _capturingFix,
                  onRetry: _captureFix,
                ),
                const SizedBox(height: 8),
                _WrongLocationRow(
                  flagged: _customerLocationDiffers,
                  onFlag: () => setState(() => _customerLocationDiffers = true),
                ),
                const Divider(height: 28),

                // ── Photo ───────────────────────────────────────────────
                Text(
                  strings.podPhotoSection,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                if (_photo != null) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(CourierTheme.radius),
                    // A proof we cannot render is a proof we should not claim to
                    // hold — hence the explicit fallback rather than an empty box.
                    child: buildProofImage(
                      _photo!,
                      height: 200,
                      fallback: const SizedBox(
                        height: 200,
                        child: Center(child: Icon(Icons.broken_image, size: 48)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    strings.podPhotoSize(_photo!.kilobytes),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  onPressed: _takePhoto,
                  icon: const Icon(Icons.photo_camera, size: 28),
                  label: Text(
                    _photo == null
                        ? strings.podTakePhoto
                        : strings.podRetakePhoto,
                  ),
                ),
                const Divider(height: 28),

                // ── Signature ───────────────────────────────────────────
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${strings.podSignatureSection} (${strings.commonOptional})',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: _signature.clear,
                      child: Text(strings.podClearSignature),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: CourierTheme.border, width: 2),
                    borderRadius: BorderRadius.circular(CourierTheme.radius),
                    color: Colors.white,
                  ),
                  child: Signature(
                    controller: _signature,
                    height: 160,
                    backgroundColor: Colors.white,
                  ),
                ),
                const Divider(height: 28),

                // ── Recipient / OTP / cash ──────────────────────────────
                TextField(
                  controller: _recipientController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText:
                        '${strings.podRecipientLabel} (${strings.commonOptional})',
                    prefixIcon: const Icon(Icons.person_outline, size: 28),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(8),
                  ],
                  decoration: InputDecoration(
                    labelText:
                        '${strings.podOtpSection} (${strings.commonOptional})',
                    hintText: strings.podOtpHint,
                    prefixIcon: const Icon(Icons.password, size: 28),
                  ),
                ),
                if (!stop.isPaid) ...<Widget>[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _collectedController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      labelText: strings.podCollectedLabel,
                      prefixIcon: const Icon(Icons.payments, size: 28),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${strings.stopAmountToCollect}: '
                    '${formatMoney(strings, stop.amountToCollect)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
          Material(
            color: CourierTheme.surfaceMuted,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: BigActionButton(
                  label: strings.podSubmit,
                  icon: Icons.check_circle_outline,
                  color: CourierTheme.success,
                  busy: _submitting,
                  onPressed: _submit,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _takePhoto() async {
    final captured = await ref.read(podCaptureServiceProvider).capturePhoto();
    if (!mounted) return;
    if (captured == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.s.podCameraUnavailable)),
      );
      return;
    }
    setState(() => _photo = captured);
  }

  Future<void> _submit() async {
    final strings = context.s;
    final capture = ref.read(podCaptureServiceProvider);

    final hasSignature = _signature.isNotEmpty;
    final otp = _otpController.text.trim();

    // At least one piece of evidence. The required set is per-POS-Profile on the
    // backend (B4); the client enforces the floor so a courier is not told "no"
    // after a round trip.
    if (_photo == null && !hasSignature && otp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.podNothingCaptured)),
      );
      return;
    }

    // Far from the saved pin? Ask once whether the customer is elsewhere. Never
    // blocks: either answer continues with the delivery.
    if (!_customerLocationDiffers && !_askedFarFromPin) {
      _askedFarFromPin = true;
      final stop = ref.read(stopProvider(widget.invoiceId));
      final metres = farFromPinMetres(
        pinLat: stop?.latitude,
        pinLng: stop?.longitude,
        fixLat: _fix?.latitude,
        fixLng: _fix?.longitude,
        thresholdM: ref.read(runSettingsProvider).farFromPinM,
        fixIsMocked: _fix?.isMocked ?? false,
      );
      if (metres != null) {
        final here = await showFarFromPinSheet(context, metres);
        if (!mounted) return;
        if (here == true) setState(() => _customerLocationDiffers = true);
      }
    }

    // The customer's delivery code comes first, before anything is uploaded: a
    // courier who dismisses the sheet has done nothing and can simply tap again.
    // Only asked for when the server said the stop needs it; an older server that
    // says nothing is handled by the DeliveryCodeRequired branch below.
    String? deliveryCode;
    if (ref.read(stopProvider(widget.invoiceId))?.deliveryCodeRequired == true) {
      deliveryCode = await showDeliveryCodeSheet(context);
      if (deliveryCode == null || !mounted) return;
    }

    setState(() => _submitting = true);

    // Uploaded **once**. A refused delivery (wrong code, too far, stale tracking)
    // is retried below, and the proof must not go up again with it: the retry
    // shares this request_id, and a second upload is a second Delivery Proof row.
    final podResult = _podResult ??= await _uploadProof(capture, hasSignature, otp);
    if (!mounted) return;

    var firstAttempt = true;
    DispatchResult? deliveryResult;
    while (true) {
      deliveryResult = await runWithGateHandling(context, () async {
        // A retry follows a refusal, and the refusal may be about where the phone
        // was a minute ago: take the fix again rather than resending the old one.
        if (!firstAttempt) {
          final fresh =
              await ref.read(foregroundLocationServiceProvider).capture();
          if (fresh != null) _fix = fresh;
        }
        firstAttempt = false;
        return ref.read(runProvider.notifier).markDelivered(
              invoiceId: widget.invoiceId,
              requestId: _requestId,
              fix: _fix,
              collectedAmount:
                  double.tryParse(_collectedController.text.trim()),
              recipientName: _recipientController.text.trim(),
              deliveryCode: deliveryCode,
              customerLocationDiffers: _customerLocationDiffers,
            );
      });
      if (!mounted) return;

      final failure = deliveryResult?.failure;
      if (deliveryResult == null || !deliveryResult.refused || failure == null) {
        break;
      }

      if (failure.excType == ApiFailure.codeLocked) {
        await showDeliveryCodeLockedDialog(context);
        if (!mounted) return;
        setState(() => _submitting = false);
        context.go(AppRoutes.runSheet);
        return;
      }

      if (failure.excType == ApiFailure.codeWrong ||
          failure.excType == ApiFailure.codeRequired) {
        deliveryCode = await showDeliveryCodeSheet(
          context,
          error: failure.excType == ApiFailure.codeWrong
              ? (failure.serverMessage ?? strings.deliveryCodeWrongFallback)
              : null,
        );
        if (deliveryCode == null || !mounted) {
          if (mounted) setState(() => _submitting = false);
          return;
        }
        continue;
      }

      // A location refusal the courier closed, or a refusal this screen has no
      // special handling for. Nothing was delivered: stay here, proof kept.
      setState(() => _submitting = false);
      return;
    }

    if (!mounted) return;
    setState(() => _submitting = false);

    final landed = podResult.sent && (deliveryResult?.sent ?? false);
    final noFix = deliveryResult?.response?['location_report'] == 'no_fix';
    final headline = landed ? strings.commonSent : strings.commonSavedWillSend;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(noFix ? '$headline\n${strings.pinNoFixNote}' : headline),
        backgroundColor: landed ? CourierTheme.success : CourierTheme.info,
      ),
    );

    // Straight back to the run sheet rather than two pops: the next job is what
    // the courier needs, and popping twice through a context that the first pop
    // may already have torn down is how you get an intermittent crash on the one
    // screen that must never fail.
    context.go(AppRoutes.runSheet);
  }

  Future<DispatchResult> _uploadProof(
    PodCaptureService capture,
    bool hasSignature,
    String otp,
  ) async {
    final capturedAt = DateTime.now();

    // Precedence: a photo is the strongest evidence, then a signature, then an
    // OTP. Only one Delivery Proof row is created per tap, keyed on the shared
    // request_id, which is `unique` server-side.
    CapturedFile? file = _photo;
    var proofType = ProofType.photo;

    if (file == null && hasSignature) {
      final png = await _signature.toPngBytes();
      if (png != null) {
        file = await capture.storeSignature(png);
      }
      proofType = ProofType.signature;
    } else if (file == null) {
      proofType = ProofType.otp;
    }

    return ref.read(podRepositoryProvider).uploadProof(
          invoiceId: widget.invoiceId,
          requestId: _requestId,
          proofType: proofType,
          capturedAt: capturedAt,
          file: file,
          recipientName: _recipientController.text.trim(),
          otp: otp,
          fix: _fix,
          label: ref.read(stopProvider(widget.invoiceId))?.label,
        );
  }
}

/// The door pin, made visible.
///
/// Shown rather than captured silently because the accuracy figure is actionable:
/// a courier who sees "accurate to about 90 m" can step into the open and retry,
/// and that one step is the difference between a usable door pin and a useless one.
class _LocationBlock extends StatelessWidget {
  const _LocationBlock({
    required this.fix,
    required this.capturing,
    required this.onRetry,
  });

  final DeliveryFix? fix;
  final bool capturing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;

    if (capturing) {
      return Row(
        children: <Widget>[
          const SizedBox(
            height: 26,
            width: 26,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          const SizedBox(width: 14),
          Text(
            strings.podLocationCapturing,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      );
    }

    final current = fix;
    if (current == null) {
      return _Box(
        colour: CourierTheme.warning,
        icon: Icons.location_off,
        title: strings.podLocationMissing,
        // Never a blocker. The delivery goes through with no pin.
        action: OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh, size: 24),
          label: Text(strings.podLocationRetry),
        ),
      );
    }

    final weak = current.accuracyIsKnown &&
        current.accuracyM > 60; // TrackingConfig.poorAccuracyMeters

    return _Box(
      colour: current.isMocked
          ? CourierTheme.danger
          : (weak ? CourierTheme.warning : CourierTheme.success),
      icon: current.isMocked
          ? Icons.gpp_bad
          : (weak ? Icons.gps_not_fixed : Icons.gps_fixed),
      title: current.accuracyIsKnown
          ? strings.podLocationAccuracy(current.accuracyM.round())
          : strings.podLocationSection,
      subtitle: current.isMocked
          ? strings.podLocationMocked
          : (weak ? strings.podLocationWeak : null),
      action: weak || current.isMocked
          ? OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 24),
              label: Text(strings.podLocationRetry),
            )
          : null,
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.colour,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final Color colour;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.10),
        border: Border.all(color: colour.withValues(alpha: 0.55), width: 1.5),
        borderRadius: BorderRadius.circular(CourierTheme.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconBadge(icon: icon, colour: colour, size: 40, filled: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: colour,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          ],
          if (action != null) ...<Widget>[
            const SizedBox(height: 12),
            action!,
          ],
        ],
      ),
    );
  }
}

/// "Customer's location is wrong?" — the always-available way to raise the same
/// flag the far-from-pin sheet does. Once set it turns into a confirmation chip.
class _WrongLocationRow extends StatelessWidget {
  const _WrongLocationRow({required this.flagged, required this.onFlag});

  final bool flagged;
  final VoidCallback onFlag;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    if (flagged) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Chip(
          key: const ValueKey<String>('pinFlaggedChip'),
          avatar: const Icon(
            Icons.wrong_location,
            size: 20,
            color: CourierTheme.success,
          ),
          label: Text(strings.pinWrongFlagged),
          backgroundColor: CourierTheme.success.withValues(alpha: 0.10),
          side: BorderSide(
            color: CourierTheme.success.withValues(alpha: 0.55),
          ),
        ),
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: const ValueKey<String>('pinWrongLink'),
        onPressed: onFlag,
        icon: const Icon(Icons.wrong_location, size: 20),
        label: Text(strings.pinWrongLink),
      ),
    );
  }
}

/// "You are about N m from the saved location. Is the customer at a different
/// place?" Resolves true for "the customer is here", false for "just deliver",
/// and null when dismissed — which the caller treats as "just deliver".
Future<bool?> showFarFromPinSheet(BuildContext context, int metres) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final strings = sheetContext.s;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.wrong_location,
                    size: 34,
                    color: CourierTheme.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      strings.pinFarQuestion(metres),
                      key: const ValueKey<String>('pinFarQuestion'),
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              BigActionButton(
                key: const ValueKey<String>('pinFarYes'),
                label: strings.pinFarYes,
                icon: Icons.pin_drop,
                color: CourierTheme.info,
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                key: const ValueKey<String>('pinFarNo'),
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: Text(strings.pinFarNo),
              ),
            ],
          ),
        ),
      );
    },
  );
}
