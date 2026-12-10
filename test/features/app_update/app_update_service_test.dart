import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/app_update/data/app_update_service.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);

  final ResponseBody Function(RequestOptions) respond;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: <String, List<String>>{
    Headers.contentTypeHeader: <String>['application/json'],
  },
);

AppUpdateService _service(_Adapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://erp.example'))
    ..httpClientAdapter = adapter;
  return AppUpdateService(dio);
}

void main() {
  test(
    'asks for platform, build and app=courier and parses the verdict',
    () async {
      final adapter = _Adapter(
        (_) => _json(<String, dynamic>{
          'message': <String, dynamic>{
            'app': 'courier',
            'update_required': true,
            'minimum_build': 110,
            'latest_build': 112,
            'download_url': 'https://erp.example/courier/download/',
            'message': 'Update',
          },
        }),
      );

      final result = await _service(
        adapter,
      ).fetchRequirement(platform: 'android', buildNumber: 104);

      final query = adapter.last!.queryParameters;
      expect(
        adapter.last!.path,
        '/api/method/jarz_pos.api.app_release.get_app_requirement',
      );
      expect(query['platform'], 'android');
      expect(query['app'], 'courier');
      expect(query['build_number'], '104');
      expect(result.updateRequired, isTrue);
      expect(result.minimumBuild, 110);
      expect(result.downloadUrl, 'https://erp.example/courier/download/');
    },
  );

  test('every failure shape means "carry on"', () async {
    final cases = <ResponseBody Function(RequestOptions)>[
      (_) => _json(<String, dynamic>{'exc': 'boom'}, 500),
      (_) => ResponseBody.fromString('<html>bad gateway</html>', 502),
      (_) => _json(<String, dynamic>{'message': 'not a map'}),
      (_) => _json(<dynamic>[1, 2]),
      (_) => throw DioException(requestOptions: RequestOptions()),
    ];
    for (final respond in cases) {
      final result = await _service(
        _Adapter(respond),
      ).fetchRequirement(platform: 'android', buildNumber: 1);
      expect(result.updateRequired, isFalse);
    }
  });
}
