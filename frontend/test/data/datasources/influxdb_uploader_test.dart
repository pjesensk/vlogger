import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/data/datasources/influxdb_uploader.dart';
import 'package:vlogger_app/domain/entities/telemetry_reading.dart';

void main() {
  group('InfluxDbUploader', () {
    late InfluxDbUploader uploader;

    setUp(() {
      uploader = InfluxDbUploader(
        baseUrl: 'http://localhost:8086',
        org: 'test-org',
        bucket: 'test-bucket',
        token: 'test-token',
      );
    });

    tearDown(() {
      uploader.dispose();
    });

    test('constructor accepts custom parameters', () {
      // Just verifying it doesn't throw
      expect(uploader, isNotNull);
    });

    test('uploadReadings returns true for empty list', () async {
      final result = await uploader.uploadReadings(
        vehicleId: 'bmw_m140i',
        readings: [],
      );
      expect(result, true);
    });

    test('uploadReadings returns false on connection failure', () async {
      // Using invalid URL scheme to trigger immediate failure
      final badUploader = InfluxDbUploader(
        baseUrl: 'http://localhost:1', // port 1 should refuse immediately
        org: 'test',
        bucket: 'test',
        token: 'test',
      );

      final readings = [
        TelemetryReading(
          sessionId: 1,
          pidCode: '0C',
          pidName: 'engine_rpm',
          value: 2450.0,
          unit: 'rpm',
          timestamp: DateTime(2026, 7, 9, 10, 0, 0),
        ),
      ];

      final result = await badUploader.uploadReadings(
        vehicleId: 'bmw_m140i',
        readings: readings,
      );

      expect(result, false);
      badUploader.dispose();
    }, timeout: const Timeout(Duration(seconds: 10)));

    test('dispose does not throw', () {
      final u = InfluxDbUploader(
        baseUrl: 'http://localhost:8086',
        org: 'test',
        bucket: 'test',
        token: 'test',
      );
      expect(() => u.dispose(), returnsNormally);
    });
  });
}
