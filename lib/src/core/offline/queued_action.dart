import 'package:flutter/foundation.dart';

/// What kind of write is queued. Kept as a stable string on disk so an app
/// upgrade cannot orphan a courier's unsent deliveries.
enum ActionKind {
  registerDevice('register_device'),
  startDuty('start_duty'),
  endDuty('end_duty'),
  markArrived('mark_arrived'),
  markDelivered('mark_delivered'),
  markFailed('mark_failed'),
  /// The courier set off toward one customer. Gates that customer's live map,
  /// so it is latency-sensitive — but it stays in the same FIFO lane as
  /// everything else, because hoisting it would break the ordering
  /// `mark_delivered` -> `upload_proof` depends on. Positions never delay it:
  /// they travel in a separate ping buffer, not this queue.
  startLeg('start_leg'),
  endLeg('end_leg'),
  uploadProof('upload_proof'),
  declareDeposit('declare_deposit'),
  ingestPings('ingest_pings');

  const ActionKind(this.wireName);

  final String wireName;

  static ActionKind fromWireName(String value) {
    return ActionKind.values.firstWhere(
      (kind) => kind.wireName == value,
      orElse: () => ActionKind.markArrived,
    );
  }

  /// Actions the courier is explicitly told about. Pings are infrastructure —
  /// nobody wants a toast because a GPS fix is queued.
  bool get isUserVisible => this != ActionKind.ingestPings;
}

enum QueuedActionStatus {
  pending('pending'),

  /// Landed on the server.
  processed('processed'),

  /// Out of retries, or rejected with a 4xx. Needs a human.
  error('error');

  const QueuedActionStatus(this.wireName);

  final String wireName;

  static QueuedActionStatus fromWireName(String? value) {
    return QueuedActionStatus.values.firstWhere(
      (status) => status.wireName == value,
      orElse: () => QueuedActionStatus.pending,
    );
  }
}

/// One durable, replayable write.
///
/// [requestId] is the whole point: it is the client-generated idempotency key
/// the backend dedupes on (`Delivery Proof.request_id`,
/// `Courier Deposit Declaration.request_id`, and the `request_id` kwarg on all
/// three transitions in COURIER_CONTRACTS.md §5). It is generated **once, when
/// the courier taps**, and reused for every replay — so a flaky link cannot turn
/// one delivery into three.
@immutable
class QueuedAction {
  const QueuedAction({
    required this.id,
    required this.kind,
    required this.endpoint,
    required this.payload,
    required this.requestId,
    required this.createdAt,
    this.status = QueuedActionStatus.pending,
    this.attempts = 0,
    this.filePath,
    this.fileBytes,
    this.fileField = 'file',
    this.error,
    this.nextAttemptAt,
    this.label,
  });

  final String id;
  final ActionKind kind;
  final String endpoint;
  final Map<String, dynamic> payload;
  final String requestId;
  final DateTime createdAt;
  final QueuedActionStatus status;
  final int attempts;

  /// Local path of the compressed photo / signature PNG, when [kind.isUpload].
  ///
  /// Native only. A path rather than a blob because a Hive record holding a
  /// base64 image is re-encoded on every queue read, and three pending proofs
  /// would make the pending list slow to open.
  final String? filePath;

  /// The attachment by value. Web only, where there is no filesystem to point at:
  /// `image_picker_for_web` yields a `blob:` URL that `dart:io` cannot read and
  /// that dies with the tab, so persisting one would produce a queue entry that
  /// looks valid and can never be uploaded.
  ///
  /// Exactly one of [filePath] and [fileBytes] is ever set.
  final Uint8List? fileBytes;

  final String fileField;

  final String? error;

  /// Earliest wall-clock time this may be retried. Backoff lives on the record,
  /// not in the sweeper, so it survives a process restart.
  final DateTime? nextAttemptAt;

  /// Short human string for the pending-actions list ("Order SI-00123").
  /// Localisation-free on purpose: it is an id, not a sentence.
  final String? label;

  bool get isDue {
    if (status != QueuedActionStatus.pending) return false;
    final next = nextAttemptAt;
    return next == null || !next.isAfter(DateTime.now());
  }

  /// Whether this must go up as multipart.
  ///
  /// Keyed on the presence of a file, **not** on [kind]. A deposit declaration
  /// carries a receipt photo sometimes and not others, and an OTP-only proof
  /// carries none at all — so deciding by kind would silently drop a courier's
  /// receipt photo for one of those cases.
  bool get needsMultipart =>
      (filePath != null && filePath!.isNotEmpty) ||
      (fileBytes != null && fileBytes!.isNotEmpty);

  /// Filename sent with the multipart part.
  ///
  /// Derived without `dart:io`: splitting on both separators rather than
  /// `Platform.pathSeparator` costs nothing and keeps this model compilable for
  /// the web build, where there is no `Platform`.
  String get attachmentName {
    final path = filePath;
    if (path == null || path.isEmpty) {
      return '$requestId-$fileField';
    }
    final segments = path.split(RegExp(r'[/\\]'));
    return segments.isEmpty || segments.last.isEmpty
        ? '$requestId-$fileField'
        : segments.last;
  }

  QueuedAction copyWith({
    QueuedActionStatus? status,
    int? attempts,
    String? error,
    DateTime? nextAttemptAt,
    bool clearNextAttemptAt = false,
  }) {
    return QueuedAction(
      id: id,
      kind: kind,
      endpoint: endpoint,
      payload: payload,
      requestId: requestId,
      createdAt: createdAt,
      status: status ?? this.status,
      attempts: attempts ?? this.attempts,
      filePath: filePath,
      fileBytes: fileBytes,
      fileField: fileField,
      error: error ?? this.error,
      nextAttemptAt:
          clearNextAttemptAt ? null : (nextAttemptAt ?? this.nextAttemptAt),
      label: label,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind.wireName,
        'endpoint': endpoint,
        'payload': payload,
        'request_id': requestId,
        'created_at': createdAt.toIso8601String(),
        'status': status.wireName,
        'attempts': attempts,
        if (filePath != null) 'file_path': filePath,
        // Hive stores a Uint8List natively, so no base64 round-trip.
        if (fileBytes != null) 'file_bytes': fileBytes,
        'file_field': fileField,
        if (error != null) 'error': error,
        if (nextAttemptAt != null)
          'next_attempt_at': nextAttemptAt!.toIso8601String(),
        if (label != null) 'label': label,
      };

  static QueuedAction fromJson(Map<dynamic, dynamic> json) {
    return QueuedAction(
      id: (json['id'] ?? '').toString(),
      kind: ActionKind.fromWireName((json['kind'] ?? '').toString()),
      endpoint: (json['endpoint'] ?? '').toString(),
      payload: json['payload'] is Map
          ? Map<String, dynamic>.from(json['payload'] as Map)
          : <String, dynamic>{},
      requestId: (json['request_id'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
              DateTime.fromMillisecondsSinceEpoch(0),
      status: QueuedActionStatus.fromWireName(json['status'] as String?),
      attempts: (json['attempts'] as num?)?.toInt() ?? 0,
      filePath: json['file_path'] as String?,
      fileBytes: json['file_bytes'] is List<int>
          ? Uint8List.fromList(json['file_bytes'] as List<int>)
          : null,
      fileField: (json['file_field'] ?? 'file').toString(),
      error: json['error'] as String?,
      nextAttemptAt: json['next_attempt_at'] == null
          ? null
          : DateTime.tryParse(json['next_attempt_at'].toString()),
      label: json['label'] as String?,
    );
  }
}
