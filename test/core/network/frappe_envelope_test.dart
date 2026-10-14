import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/network/frappe_envelope.dart';

Response<dynamic> response(Object? body, {int status = 200}) {
  return Response<dynamic>(
    data: body,
    statusCode: status,
    requestOptions: RequestOptions(path: '/api/method/x'),
  );
}

void main() {
  group('FrappeEnvelope.unwrap', () {
    test('strips the message wrapper', () {
      final result = FrappeEnvelope.unwrap(
        response(<String, dynamic>{
          'message': <String, dynamic>{'success': true, 'stops': <dynamic>[]},
        }),
      );
      expect(result, isA<Map<dynamic, dynamic>>());
      expect((result as Map)['success'], isTrue);
    });

    test('passes through a body with no wrapper', () {
      final result = FrappeEnvelope.unwrap(response('Logged In'));
      expect(result, 'Logged In');
    });
  });

  group('FrappeEnvelope.requireSuccess', () {
    test('returns the payload on success', () {
      final payload = FrappeEnvelope.requireSuccess(
        response(<String, dynamic>{
          'message': <String, dynamic>{'success': true, 'duty': null},
        }),
      );
      expect(payload['success'], isTrue);
    });

    test('throws with the server reason when success is false', () {
      expect(
        () => FrappeEnvelope.requireSuccess(
          response(<String, dynamic>{
            'message': <String, dynamic>{
              'success': false,
              'error': 'Invoice is not Out for Delivery',
            },
          }),
        ),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.reason,
            'reason',
            'Invoice is not Out for Delivery',
          ),
        ),
      );
    });

    test('treats a payload with no success key as success', () {
      // Core Frappe endpoints (login, get_logged_user) have no envelope at all;
      // demanding one would make login always fail.
      final payload = FrappeEnvelope.requireSuccess(
        response(<String, dynamic>{
          'message': <String, dynamic>{'user': 'courier@jarz'},
        }),
      );
      expect(payload['user'], 'courier@jarz');
    });

    test('throws when a proxy or login page answered instead of the method', () {
      expect(
        () => FrappeEnvelope.requireSuccess(response('<html>Login</html>')),
        throwsA(isA<ApiFailure>()),
      );
    });

    test('a success:false with no error message still throws', () {
      expect(
        () => FrappeEnvelope.requireSuccess(
          response(<String, dynamic>{
            'message': <String, dynamic>{'success': false},
          }),
        ),
        throwsA(isA<ApiFailure>()),
      );
    });
  });

  group('FrappeEnvelope.listOf', () {
    test('extracts a list of maps', () {
      final list = FrappeEnvelope.listOf(<String, dynamic>{
        'stops': <dynamic>[
          <String, dynamic>{'invoice_id': 'SI-1'},
          <String, dynamic>{'invoice_id': 'SI-2'},
        ],
      }, 'stops');
      expect(list, hasLength(2));
      expect(list.first['invoice_id'], 'SI-1');
    });

    test('a missing key yields empty rather than throwing', () {
      // Adding a field server-side must never brick an installed app.
      expect(FrappeEnvelope.listOf(<String, dynamic>{}, 'stops'), isEmpty);
    });

    test('non-map entries are skipped', () {
      final list = FrappeEnvelope.listOf(<String, dynamic>{
        'stops': <dynamic>[
          'garbage',
          <String, dynamic>{'invoice_id': 'SI-1'},
        ],
      }, 'stops');
      expect(list, hasLength(1));
    });
  });

  group('FrappeEnvelope.fromDioException', () {
    test('surfaces the backend error message and status', () {
      final failure = FrappeEnvelope.fromDioException(
        DioException(
          requestOptions: RequestOptions(path: '/p'),
          response: Response<dynamic>(
            statusCode: 417,
            requestOptions: RequestOptions(path: '/p'),
            data: <String, dynamic>{
              'message': <String, dynamic>{'error': 'TimestampMismatchError'},
            },
          ),
        ),
      );
      expect(failure.reason, 'TimestampMismatchError');
      expect(failure.statusCode, 417);
      expect(failure.isPermanent, isTrue);
    });

    test('a connection error is retryable with no status', () {
      final failure = FrappeEnvelope.fromDioException(
        DioException(
          requestOptions: RequestOptions(path: '/p'),
          type: DioExceptionType.connectionError,
          message: 'Connection refused',
        ),
      );
      expect(failure.statusCode, isNull);
      expect(failure.isPermanent, isFalse);
    });

    test('falls back to _server_messages when there is no error key', () {
      final failure = FrappeEnvelope.fromDioException(
        DioException(
          requestOptions: RequestOptions(path: '/p'),
          response: Response<dynamic>(
            statusCode: 500,
            requestOptions: RequestOptions(path: '/p'),
            data: <String, dynamic>{'_server_messages': '["boom"]'},
          ),
        ),
      );
      expect(failure.reason, contains('boom'));
    });
  });

  group('structured refusals (exc_type)', () {
    DioException dio(Object? data, {int status = 417}) => DioException(
          requestOptions: RequestOptions(path: '/p'),
          response: Response<dynamic>(
            statusCode: status,
            requestOptions: RequestOptions(path: '/p'),
            data: data,
          ),
        );

    test('reads exc_type and the server message from a Frappe error body', () {
      final failure = FrappeEnvelope.fromDioException(
        dio(<String, dynamic>{
          'exc_type': 'DeliveryCodeWrong',
          '_server_messages':
              r'["{\"message\": \"Wrong code. <b>3</b> attempts left.\"}"]',
        }),
      );
      expect(failure.excType, 'DeliveryCodeWrong');
      expect(failure.serverMessage, 'Wrong code. 3 attempts left.');
      expect(failure.isActionableRefusal, isTrue);
    });

    test('reads exc_type from inside the message envelope', () {
      final failure = FrappeEnvelope.fromDioException(
        dio(<String, dynamic>{
          'message': <String, dynamic>{
            'success': false,
            'error': 'Too far',
            'exc_type': 'CourierTooFar',
          },
        }),
      );
      expect(failure.excType, 'CourierTooFar');
      expect(failure.reason, 'Too far');
      expect(failure.serverMessage, 'Too far');
    });

    test('a success:false envelope carries exc_type', () {
      expect(
        () => FrappeEnvelope.requireSuccess(
          response(<String, dynamic>{
            'message': <String, dynamic>{
              'success': false,
              'error': 'Stale',
              'exc_type': 'CourierTrackingStale',
            },
          }),
        ),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.excType, 'excType', 'CourierTrackingStale')
              .having((e) => e.isActionableRefusal, 'actionable', isTrue),
        ),
      );
    });

    test('an error with no exc_type is not an actionable refusal', () {
      final failure = FrappeEnvelope.fromDioException(
        dio(<String, dynamic>{'exception': 'frappe.ValidationError: nope'}),
      );
      expect(failure.excType, isNull);
      expect(failure.isActionableRefusal, isFalse);
      expect(failure.isPermanent, isTrue);
    });

    test('an unknown exc_type is not actionable', () {
      const failure = ApiFailure('x', statusCode: 417, excType: 'SomethingElse');
      expect(failure.isActionableRefusal, isFalse);
    });

    test('every gate and code type is actionable', () {
      for (final type in <String>[
        'DeliveryCodeRequired',
        'DeliveryCodeWrong',
        'DeliveryCodeLocked',
        'CourierTrackingStale',
        'CourierTooFar',
        'CourierLocationMismatch',
        'CourierMockLocation',
      ]) {
        expect(
          ApiFailure('x', statusCode: 417, excType: type).isActionableRefusal,
          isTrue,
          reason: type,
        );
      }
    });

    test('parseServerMessage tolerates junk', () {
      expect(FrappeEnvelope.parseServerMessage(null), isNull);
      expect(FrappeEnvelope.parseServerMessage('not json ['), isNull);
      expect(FrappeEnvelope.parseServerMessage('[]'), isNull);
    });
  });
}
