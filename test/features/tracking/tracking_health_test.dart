import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/tracking/data/oem_autostart.dart';
import 'package:jarz_courier/src/features/tracking/health/tracking_health.dart';

HealthCheck check(
  HealthCheckId id, {
  required bool ok,
  HealthSeverity severity = HealthSeverity.blocker,
}) {
  return HealthCheck(id: id, ok: ok, severity: severity);
}

void main() {
  group('TrackingHealth', () {
    test('all checks passing is healthy and lets duty start', () {
      const health = TrackingHealth(
        checks: <HealthCheck>[
          HealthCheck(
            id: HealthCheckId.locationPermission,
            ok: true,
            severity: HealthSeverity.blocker,
          ),
          HealthCheck(
            id: HealthCheckId.locationServices,
            ok: true,
            severity: HealthSeverity.blocker,
          ),
        ],
        manufacturer: 'google',
      );

      expect(health.isHealthy, isTrue);
      expect(health.canStartDuty, isTrue);
      expect(health.problems, isEmpty);
    });

    test('a failing blocker prevents duty from starting', () {
      final health = TrackingHealth(
        checks: <HealthCheck>[
          check(HealthCheckId.locationPermission, ok: false),
        ],
        manufacturer: 'google',
      );

      expect(health.canStartDuty, isFalse);
      expect(health.blockers, hasLength(1));
    });

    test('a failing warning does NOT prevent duty from starting', () {
      // Blocking a whole fleet because an OEM renamed a settings path would be a
      // self-inflicted outage. Warnings inform; blockers block.
      final health = TrackingHealth(
        checks: <HealthCheck>[
          check(HealthCheckId.locationPermission, ok: true),
          check(
            HealthCheckId.batteryExemption,
            ok: false,
            severity: HealthSeverity.warning,
          ),
          check(
            HealthCheckId.oemAutostart,
            ok: false,
            severity: HealthSeverity.warning,
          ),
        ],
        manufacturer: 'xiaomi',
      );

      expect(health.canStartDuty, isTrue);
      // But the courier is still told about them.
      expect(health.isHealthy, isFalse);
      expect(health.problems, hasLength(2));
    });

    test('an info-level failure is reported but never blocks', () {
      final health = TrackingHealth(
        checks: <HealthCheck>[
          check(
            HealthCheckId.queueDepth,
            ok: false,
            severity: HealthSeverity.info,
          ),
        ],
        manufacturer: 'google',
      );
      expect(health.canStartDuty, isTrue);
    });

    test('checkFor finds a row by id and returns null when absent', () {
      final health = TrackingHealth(
        checks: <HealthCheck>[check(HealthCheckId.storage, ok: true)],
        manufacturer: '',
      );
      expect(health.checkFor(HealthCheckId.storage), isNotNull);
      expect(health.checkFor(HealthCheckId.oemAutostart), isNull);
    });

    test('blocksDuty is false for a passing blocker', () {
      expect(check(HealthCheckId.locationPermission, ok: true).blocksDuty, isFalse);
      expect(check(HealthCheckId.locationPermission, ok: false).blocksDuty, isTrue);
    });
  });

  group('OemAutostart', () {
    test('recognises the manufacturers that ship an app killer', () {
      for (final manufacturer in <String>[
        'Xiaomi',
        'redmi',
        'POCO',
        'OPPO',
        'realme',
        'vivo',
        'HUAWEI',
        'HONOR',
        'samsung',
      ]) {
        expect(
          OemAutostart.isAggressive(manufacturer),
          isTrue,
          reason: '$manufacturer should be treated as aggressive',
        );
      }
    });

    test('stock-Android makers are not nagged', () {
      // An unfixable "problem" row on a Pixel would teach couriers to ignore the
      // whole health screen.
      expect(OemAutostart.isAggressive('Google'), isFalse);
      expect(OemAutostart.isAggressive('Nokia'), isFalse);
      expect(OemAutostart.isAggressive('motorola'), isFalse);
      expect(OemAutostart.isAggressive(''), isFalse);
    });

    test('targetFor is case-insensitive and matches on a substring', () {
      final target = OemAutostart.targetFor('Xiaomi Redmi Note 12');
      expect(target, isNotNull);
      expect(target!.components.first, startsWith('com.miui.securitycenter/'));
      expect(target.label, contains('Autostart'));
    });

    test('every target carries at least one component and a label', () {
      // A half-filled entry produces a dead "Fix" button, which is worse than no
      // button at all.
      for (final target in OemAutostart.targets) {
        expect(target.components, isNotEmpty);
        expect(target.label, isNotEmpty);
        expect(target.manufacturer, target.manufacturer.toLowerCase());
      }
    });

    test('every component is a package/activity pair', () {
      // A bare package name silently produces an unresolvable intent, which is
      // exactly how the Samsung entry failed on a real device.
      for (final target in OemAutostart.targets) {
        for (final component in target.components) {
          expect(component.split('/').length, 2, reason: component);
          expect(component.split('/').first, isNotEmpty, reason: component);
          expect(component.split('/').last, isNotEmpty, reason: component);
        }
      }
    });

    test('Samsung prefers app settings over its own list', () {
      // One UI's "Background usage limits" only lists apps the system already
      // classified, so a fresh install is absent from it — the courier hunts for
      // a row that does not exist. App info is one tap from Battery.
      final samsung = OemAutostart.targetFor('samsung SM-A546E');
      expect(samsung, isNotNull);
      expect(samsung!.preferAppSettings, isTrue);
      expect(samsung.label, contains('Battery'));
    });
  });
}
