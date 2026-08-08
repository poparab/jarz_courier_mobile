import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/constants/tracking_config.dart';
import 'package:jarz_courier/src/features/tracking/data/models/location_ping.dart';
import 'package:jarz_courier/src/features/tracking/data/ping_buffer.dart';

LocationPing ping({
  double lat = 30.0444,
  double lng = 31.2357,
  double accuracy = 12,
  bool mocked = false,
  bool stationary = false,
  DateTime? at,
}) {
  return LocationPing(
    latitude: lat,
    longitude: lng,
    capturedAt: at ?? DateTime(2026, 8, 8, 11),
    accuracyM: accuracy,
    isMocked: mocked,
    stationary: stationary,
  );
}

void main() {
  group('PingBuffer', () {
    late PingBuffer buffer;

    setUp(() {
      buffer = PingBuffer.memoryOnly();
    });

    test('starts empty', () async {
      expect(await buffer.depth(), 0);
      expect((await buffer.takeBatch()).isEmpty, isTrue);
    });

    test('buffers a fix', () async {
      await buffer.add(ping());
      expect(await buffer.depth(), 1);
    });

    test('takeBatch does NOT remove anything', () async {
      // The whole reason a missing `ingest_pings` endpoint is survivable: a failed
      // flush must leave the batch intact.
      await buffer.add(ping());
      await buffer.add(ping());

      final batch = await buffer.takeBatch();

      expect(batch.pings, hasLength(2));
      expect(await buffer.depth(), 2);
    });

    test('commit removes exactly the batch that was taken', () async {
      await buffer.add(ping(lat: 1));
      await buffer.add(ping(lat: 2));
      await buffer.add(ping(lat: 3));

      final batch = await buffer.takeBatch(limit: 2);
      await buffer.commit(batch);

      expect(await buffer.depth(), 1);
      final remaining = await buffer.takeBatch();
      expect(remaining.pings.single.latitude, 3);
    });

    test('a batch is capped at the configured size', () async {
      for (var i = 0; i < TrackingConfig.flushBatchSize + 25; i++) {
        await buffer.add(ping());
      }
      final batch = await buffer.takeBatch();
      expect(batch.pings, hasLength(TrackingConfig.flushBatchSize));
    });

    test('batches come out oldest first', () async {
      await buffer.add(ping(lat: 1, at: DateTime(2026, 8, 8, 9)));
      await buffer.add(ping(lat: 2, at: DateTime(2026, 8, 8, 10)));

      final batch = await buffer.takeBatch();
      expect(batch.pings.first.latitude, 1);
    });

    test('committing an empty batch is a no-op', () async {
      await buffer.add(ping());
      await buffer.commit(const PingBatch(pings: <LocationPing>[], consumed: 0));
      expect(await buffer.depth(), 1);
    });

    test('drops the OLDEST fixes when the cap is reached', () async {
      // A courier with no data for a whole shift must not fill the phone, and the
      // most recent position is the one dispatch actually needs.
      for (var i = 0; i < TrackingConfig.maxBufferedPings + 10; i++) {
        await buffer.add(ping(lat: i.toDouble()));
      }

      expect(await buffer.depth(), TrackingConfig.maxBufferedPings);
      final batch = await buffer.takeBatch(limit: 1);
      expect(batch.pings.single.latitude, greaterThanOrEqualTo(10));
    });
  });

  group('LocationPing', () {
    test('serialises the wire shape', () {
      final json = ping(accuracy: 15, mocked: true, stationary: true).toJson();

      expect(json['latitude'], 30.0444);
      expect(json['longitude'], 31.2357);
      expect(json['accuracy_m'], 15);
      expect(json['is_mocked'], isTrue);
      expect(json['stationary'], isTrue);
      // UTC on the wire: a courier phone's local offset is not something the
      // server should have to guess at.
      expect(json['captured_at'], endsWith('Z'));
    });

    test('captured_at is the handset time, not the upload time', () {
      // The two differ by hours for anything queued in a dead zone. Stamping on
      // upload would draw a straight line through the desert.
      final at = DateTime.utc(2026, 8, 8, 6, 30);
      expect(
        LocationPing(latitude: 1, longitude: 2, capturedAt: at)
            .toJson()['captured_at'],
        at.toIso8601String(),
      );
    });

    test('round-trips through JSON', () {
      final original = ping(accuracy: 9, mocked: true);
      final restored = LocationPing.fromJson(original.toJson());

      expect(restored.latitude, original.latitude);
      expect(restored.longitude, original.longitude);
      expect(restored.accuracyM, original.accuracyM);
      expect(restored.isMocked, isTrue);
    });

    test('a corrupt record degrades to zeros rather than throwing', () {
      final restored = LocationPing.fromJson(<String, dynamic>{});
      expect(restored.latitude, 0);
      expect(restored.accuracyM, 0);
    });
  });

  group('DeliveryFix', () {
    final at = DateTime.utc(2026, 8, 8, 12);

    test('accuracy 0 means unknown, never "perfect"', () {
      // Mirrors services.geo_resolution.accuracy_is_known() on the backend.
      // Reading 0 as "accurate to 0 m" silently corrupts the door-pin consensus.
      final unknown = DeliveryFix(
        latitude: 30,
        longitude: 31,
        accuracyM: 0,
        capturedAt: at,
      );
      expect(unknown.accuracyIsKnown, isFalse);

      final known = DeliveryFix(
        latitude: 30,
        longitude: 31,
        accuracyM: 8,
        capturedAt: at,
      );
      expect(known.accuracyIsKnown, isTrue);
    });

    test('toPayload uses the frozen §5 keyword names', () {
      // Frappe drops keys it does not recognise WITHOUT raising, so a rename here
      // presents as a door pin that silently never arrives.
      final fix = DeliveryFix(
        latitude: 30.5,
        longitude: 31.5,
        accuracyM: 11,
        capturedAt: at,
        isMocked: true,
      );
      final payload = fix.toPayload();

      expect(payload.keys.toSet(), <String>{
        'latitude',
        'longitude',
        'accuracy_m',
        'is_mocked',
      });
      expect(payload['is_mocked'], isTrue);
    });
  });
}
