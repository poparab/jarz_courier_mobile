import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/env/app_build_identity.dart';
import 'package:jarz_courier/src/core/network/app_identity_interceptor.dart';
import 'package:jarz_courier/src/core/network/app_upgrade_signal.dart';

/// Answers every request with [status]/[body] and remembers what was sent.
class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({this.status = 200, this.body = '{}'});

  final int status;
  final String body;
  final List<RequestOptions> seen = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return ResponseBody.fromString(
      body,
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_RecordingAdapter adapter, AppBuildIdentityLoader loader) {
  final dio = Dio(BaseOptions(baseUrl: 'https://erp.example'));
  dio.httpClientAdapter = adapter;
  dio.interceptors.add(AppIdentityInterceptor(loader: loader));
  return dio;
}

void main() {
  tearDown(AppUpgradeSignal.instance.clear);

  test(
    'every request carries app, build and platform, never X-Jarz-Build',
    () async {
      final adapter = _RecordingAdapter();
      final dio = _dio(
        adapter,
        () async => const AppBuildIdentity(
          platform: 'android',
          buildNumber: 142,
          version: '1.3.0+142',
        ),
      );

      await dio.get<dynamic>('/a');
      await dio.post<dynamic>('/b', data: <String, dynamic>{'x': 1});

      expect(adapter.seen, hasLength(2));
      for (final request in adapter.seen) {
        expect(request.headers['X-Jarz-App'], 'courier');
        expect(request.headers['X-Jarz-App-Build'], '142');
        expect(request.headers['X-Jarz-Platform'], 'android');
        expect(request.headers.containsKey('X-Jarz-Build'), isFalse);
      }
    },
  );

  test(
    'an unreadable build still sends the app and platform headers',
    () async {
      final adapter = _RecordingAdapter();
      final dio = _dio(adapter, () async => throw StateError('no plugin'));

      await dio.get<dynamic>('/a');

      final headers = adapter.seen.single.headers;
      expect(headers['X-Jarz-App'], 'courier');
      expect(headers.containsKey('X-Jarz-App-Build'), isFalse);
      expect(headers['X-Jarz-Platform'], isNotEmpty);
      expect(headers.containsKey('X-Jarz-Build'), isFalse);
    },
  );

  test(
    'HTTP 426 is published to the update signal with the server body',
    () async {
      final adapter = _RecordingAdapter(
        status: 426,
        body: jsonEncode(<String, dynamic>{
          'update_required': true,
          'minimum_build': 150,
          'download_url': 'https://erp.example/courier/download/',
          'message': 'Please update',
        }),
      );
      final dio = _dio(
        adapter,
        () async => const AppBuildIdentity(
          platform: 'android',
          buildNumber: 142,
          version: '1.3.0+142',
        ),
      );

      await expectLater(dio.get<dynamic>('/a'), throwsA(isA<DioException>()));

      final refusal = AppUpgradeSignal.instance.refusal.value;
      expect(refusal, isNotNull);
      expect(refusal!.minimumBuild, 150);
      expect(refusal.downloadUrl, 'https://erp.example/courier/download/');
      expect(refusal.message, 'Please update');
    },
  );

  test(
    'a 426 with an HTML body still raises the signal with safe defaults',
    () {
      final refusal = readUpgradeRefusal('<html>proxy</html>');
      expect(refusal.minimumBuild, 0);
      expect(refusal.downloadUrl, isEmpty);
    },
  );

  test('other errors do not raise the signal', () async {
    final adapter = _RecordingAdapter(status: 500);
    final dio = _dio(
      adapter,
      () async => const AppBuildIdentity(
        platform: 'android',
        buildNumber: 1,
        version: '1.0.0+1',
      ),
    );
    await expectLater(dio.get<dynamic>('/a'), throwsA(isA<DioException>()));
    expect(AppUpgradeSignal.instance.refusal.value, isNull);
  });
}
