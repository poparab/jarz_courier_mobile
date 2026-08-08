import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/constants/api_endpoints.dart';
import 'package:jarz_courier/src/core/constants/app_routes.dart';

void main() {
  group('ApiEndpoints', () {
    // Frappe silently drops what it does not recognise, so a typo in a method
    // path presents as "nothing ever happens" rather than a 404 anyone notices.
    // These assertions are the cheapest possible guard against that.
    test('courier endpoints all target the jarz_courier app', () {
      const courierEndpoints = <String>[
        ApiEndpoints.registerDevice,
        ApiEndpoints.unbindDevice,
        ApiEndpoints.getMyDevice,
        ApiEndpoints.startDuty,
        ApiEndpoints.endDuty,
        ApiEndpoints.getActiveDuty,
        ApiEndpoints.getDutySummary,
        ApiEndpoints.getMyRun,
        ApiEndpoints.getStopDetail,
        ApiEndpoints.markArrived,
        ApiEndpoints.markDelivered,
        ApiEndpoints.markFailed,
        ApiEndpoints.getFailureReasons,
        ApiEndpoints.uploadProof,
        ApiEndpoints.getProofs,
        ApiEndpoints.getStatement,
        ApiEndpoints.declareDeposit,
        ApiEndpoints.ingestPings,
      ];

      for (final endpoint in courierEndpoints) {
        expect(
          endpoint.startsWith('/api/method/jarz_courier.api.'),
          isTrue,
          reason: '$endpoint must live in jarz_courier',
        );
      }
    });

    test('nothing calls jarz_pos or the Woo app directly', () {
      // The courier app talks to jarz_courier and core Frappe only. Reaching into
      // jarz_pos would bypass the layering in COURIER_CONTRACTS.md §9.
      const all = <String>[
        ApiEndpoints.login,
        ApiEndpoints.logout,
        ApiEndpoints.getLoggedUser,
        ApiEndpoints.registerDevice,
        ApiEndpoints.getMyRun,
        ApiEndpoints.markDelivered,
        ApiEndpoints.uploadProof,
        ApiEndpoints.getStatement,
      ];
      for (final endpoint in all) {
        expect(endpoint, isNot(contains('jarz_pos')));
        expect(endpoint, isNot(contains('jarz_woocommerce')));
      }
    });

    test('the three transitions live in api.run', () {
      expect(ApiEndpoints.markArrived, endsWith('.run.mark_arrived'));
      expect(ApiEndpoints.markDelivered, endsWith('.run.mark_delivered'));
      expect(ApiEndpoints.markFailed, endsWith('.run.mark_failed'));
    });

    test('auth uses core Frappe, not a bespoke endpoint', () {
      expect(ApiEndpoints.login, '/api/method/login');
      expect(ApiEndpoints.logout, '/api/method/logout');
      expect(
        ApiEndpoints.getLoggedUser,
        '/api/method/frappe.auth.get_logged_user',
      );
    });
  });

  group('AppRoutes', () {
    test('stop and POD paths are built from the invoice id', () {
      expect(AppRoutes.stopDetail('SI-0001'), '/run/SI-0001');
      expect(AppRoutes.podCapture('SI-0001'), '/run/SI-0001/pod');
    });

    test('the built paths match the declared patterns', () {
      expect(AppRoutes.stopDetailPattern, '/run/:id');
      expect(AppRoutes.podCapturePattern, '/run/:id/pod');
      expect(
        AppRoutes.stopDetail('X').replaceAll('X', ':id'),
        AppRoutes.stopDetailPattern,
      );
    });
  });
}
