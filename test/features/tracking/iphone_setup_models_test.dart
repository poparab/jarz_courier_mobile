import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/tracking/data/iphone_setup_repository.dart';

void main() {
  group('TrackingStatus', () {
    test('never heard is null, not zero', () {
      final status = TrackingStatus.fromJson(<String, dynamic>{
        'last_position_age_sec': null,
        'desired_mode': 1,
        'open_stops': 0,
        'pinned_stops': 0,
        'duty_open': false,
      });

      expect(status.everHeard, isFalse);
      expect(status.isLive, isFalse);
      expect(status.lastPositionAgeSec, isNull);
    });

    test('a recent position is live', () {
      final status = TrackingStatus.fromJson(<String, dynamic>{
        'last_position_age_sec': 45,
        'device_mode': 2,
        'desired_mode': 2,
        'open_stops': 3,
        'pinned_stops': 1,
        'duty_open': true,
      });

      expect(status.isLive, isTrue);
      expect(status.deviceMode, TrackingStatus.modeMove);
      expect(status.openStops, 3);
      expect(status.pinnedStops, 1);
      expect(status.dutyOpen, isTrue);
    });

    test('a position older than the Redis window is not live', () {
      final status = TrackingStatus.fromJson(<String, dynamic>{
        'last_position_age_sec': 25 * 60,
        'desired_mode': 1,
      });

      expect(status.everHeard, isTrue);
      expect(status.isLive, isFalse);
    });

    test('a missing mode is null rather than a guess', () {
      final status = TrackingStatus.fromJson(<String, dynamic>{'desired_mode': 1});
      expect(status.deviceMode, isNull);
    });
  });

  group('OwnTracksSetup', () {
    test('parses the wire shape and tolerates absent keys', () {
      final setup = OwnTracksSetup.fromJson(<String, dynamic>{
        'inline_url': 'owntracks:///config?inline=abc',
        'app_store_url': 'https://apps.apple.com/app/owntracks/id692424691',
        'ingest_url': 'https://x/api/method/ingest',
        'tracker_id': 'MA',
      });

      expect(setup.inlineUrl, startsWith('owntracks:///config?inline='));
      expect(setup.trackerId, 'MA');
      expect(OwnTracksSetup.fromJson(<String, dynamic>{}).inlineUrl, isEmpty);
    });
  });
}
