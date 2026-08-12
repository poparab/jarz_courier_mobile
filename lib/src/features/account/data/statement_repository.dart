import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../../core/offline/json_cache.dart';
import '../../../core/offline/queued_action.dart';
import '../../pod/data/captured_file.dart';
import 'models/courier_statement.dart';

/// C6/C7 — the courier's statement (read) and the deposit declaration (write).
///
/// The declaration is the **only** write on the money path in the entire app, and
/// it is a claim, not an accounting entry: nothing moves in the ledger until a
/// manager confirms it and `jarz_pos` posts the Journal Entry
/// (COURIER_CONTRACTS.md §9).
class StatementRepository {
  StatementRepository({
    required Dio dio,
    required ActionDispatcher dispatcher,
    required JsonCache cache,
  })  : _dio = dio,
        _dispatcher = dispatcher,
        _cache = cache;

  final Dio _dio;
  final ActionDispatcher _dispatcher;
  final JsonCache _cache;

  /// Fetches the statement, caching it so the screen renders offline.
  ///
  /// The cached copy carries its own `as_of`, which the UI shows — a stale balance
  /// that looks live is worse than no balance.
  Future<CourierStatement> getStatement() async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getStatement);
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.getStatement,
      );
      final raw = payload['statement'];
      final statement = CourierStatement.fromJson(
        raw is Map ? Map<String, dynamic>.from(raw) : payload,
      );
      await _cache.writeMap(HiveKeys.statement, statement.toJson());
      return statement;
    } catch (error) {
      final cached = await _cache.readMap(HiveKeys.statement);
      if (cached == null) rethrow;
      return CourierStatement.fromJson(cached);
    }
  }

  /// Declares a cash hand-over.
  ///
  /// Queued like everything else: a courier handing cash to a branch manager in a
  /// basement stockroom must be able to record it there and then. The `request_id`
  /// is what makes that safe — `Courier Deposit Declaration.request_id` is `unique`
  /// server-side, so one hand-over can never be declared twice however many times
  /// the queue replays it.
  Future<DispatchResult> declareDeposit({
    required double amount,
    required DepositMethod method,
    String? reference,
    String? notes,
    CapturedFile? photo,
    String? dutyName,
  }) {
    return _dispatcher.dispatch(
      kind: ActionKind.declareDeposit,
      endpoint: ApiEndpoints.declareDeposit,
      // The receipt photo rides along as multipart when present. Path on native,
      // bytes on web.
      filePath: photo?.path,
      fileBytes: photo?.data,
      // `Courier Deposit Declaration.photo` is the Attach field.
      fileField: 'photo',
      payload: <String, dynamic>{
        'amount': amount,
        'method': method.wireName,
        if (reference != null && reference.isNotEmpty) 'reference': reference,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (dutyName != null && dutyName.isNotEmpty) 'duty': dutyName,
      },
      label: amount.toStringAsFixed(0),
    );
  }
}

final statementRepositoryProvider = Provider<StatementRepository>((ref) {
  return StatementRepository(
    dio: ref.watch(dioProvider),
    dispatcher: ref.watch(actionDispatcherProvider),
    cache: ref.watch(runCacheProvider),
  );
});
