import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/timing_config.dart';
import '../diagnostics/error_reporter.dart';
import '../env/env.dart';
import '../session/session_manager.dart';
import 'app_identity_interceptor.dart';
import 'cookie_manager.dart';

/// Attaches the Frappe session and the multi-tenant site header, and clears a
/// dead session on 401.
///
/// On **web the cookie handling is skipped entirely**, and that is not an
/// optimisation — doing it would silently break the session:
///
/// * a browser refuses to let JavaScript set the `Cookie` header, so
///   `attachTo` would be dropped by the XHR layer rather than raising; and
/// * `Set-Cookie` is invisible to JS, so `saveFromResponse` would never fire and
///   no `sid` would ever be stored.
///
/// The browser already sends and stores the session cookie for same-origin
/// requests, which is what the courier web app is — it is served from the same
/// host as the API. So the correct amount of cookie code on web is none.
///
/// One deliberate difference from the POS app's `SessionInterceptor`:
/// **it does not enqueue failed requests.** The POS version inspects the path
///    for the substring `create` and pushes matching failures into the offline
///    queue from inside an error handler. That is both too narrow (it misses
///    every other write) and too magical (the caller cannot tell whether its
///    action was queued). Here, queueing is explicit and happens *before* the
///    request — see `ActionDispatcher`. An interceptor's job is transport.
class SessionInterceptor extends Interceptor {
  SessionInterceptor({
    required SessionManager sessionManager,
    required CookieManager cookieManager,
    required String frappeSite,
  })  : _sessionManager = sessionManager,
        _cookieManager = cookieManager,
        _frappeSite = frappeSite;

  final SessionManager _sessionManager;
  final CookieManager _cookieManager;
  final String _frappeSite;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!kIsWeb) {
      await _cookieManager.attachTo(options);

      // Belt and braces: if the full cookie jar is missing but we still hold a
      // sid, a bare `sid=` header authenticates just as well.
      if (options.headers['Cookie'] == null) {
        final sid = await _sessionManager.getSessionId();
        if (sid != null && sid.isNotEmpty) {
          options.headers['Cookie'] = 'sid=$sid';
        }
      }
    }

    // Multi-tenant routing. Never set Host — that breaks domain-based TLS
    // routing on the reverse proxy.
    if (_frappeSite.isNotEmpty) {
      options.headers['X-Frappe-Site-Name'] = _frappeSite;
    }

    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    if (!kIsWeb) {
      await _cookieManager.saveFromResponse(response);

      final setCookie = response.headers['set-cookie'];
      if (setCookie != null) {
        for (final cookie in setCookie) {
          if (cookie.startsWith('sid=')) {
            final sid = cookie.split(';').first.split('=').last;
            if (sid.isNotEmpty && sid != 'Guest') {
              await _sessionManager.saveSessionId(sid);
            }
            break;
          }
        }
      }
    }

    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401) {
      await _sessionManager.clearSession();
      await _cookieManager.clear();
    }

    ErrorReporter.instance.capture(
      source: 'Dio',
      summary: '${err.requestOptions.method} ${err.requestOptions.path} failed',
      error: err.message ?? err.type.name,
      details: <String, Object?>{
        'status': err.response?.statusCode,
        'type': err.type.name,
      },
    );

    handler.next(err);
  }
}

final cookieManagerProvider = Provider<CookieManager>((ref) {
  return const CookieManager();
});

/// The app's single Dio instance for JSON calls.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: erpBaseUrl,
      connectTimeout: NetworkTimeouts.httpConnect,
      receiveTimeout: NetworkTimeouts.httpReceive,
      sendTimeout: NetworkTimeouts.httpSend,
      headers: const <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );

  dio.interceptors.add(
    SessionInterceptor(
      sessionManager: ref.watch(sessionManagerProvider),
      cookieManager: ref.watch(cookieManagerProvider),
      frappeSite: frappeSiteName,
    ),
  );
  dio.interceptors.add(AppIdentityInterceptor());

  if (kDebugMode) {
    dio.interceptors.add(
      LogInterceptor(
        requestBody: true,
        responseBody: false,
        error: true,
        logPrint: (object) => debugPrint('HTTP: $object'),
      ),
    );
  }

  return dio;
});

/// A second instance for multipart POD uploads. Separate because the timeouts
/// are an order of magnitude longer, and a 90-second receive timeout on the
/// run-sheet fetch would leave a courier staring at a spinner.
final uploadDioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: erpBaseUrl,
      connectTimeout: NetworkTimeouts.httpConnect,
      receiveTimeout: NetworkTimeouts.uploadReceive,
      sendTimeout: NetworkTimeouts.uploadSend,
      headers: const <String, String>{'Accept': 'application/json'},
    ),
  );

  dio.interceptors.add(
    SessionInterceptor(
      sessionManager: ref.watch(sessionManagerProvider),
      cookieManager: ref.watch(cookieManagerProvider),
      frappeSite: frappeSiteName,
    ),
  );
  dio.interceptors.add(AppIdentityInterceptor());

  return dio;
});
