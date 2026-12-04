import 'dart:convert';
import 'dart:io';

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
          pidName: 'Engine RPM',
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

    group('record schema (FR-PROD-014)', () {
      late HttpServer server;
      late List<String> bodies;
      late List<Uri> uris;
      late List<String?> auth;

      setUp(() async {
        bodies = [];
        uris = [];
        auth = [];
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) async {
          bodies.add(await utf8.decoder.bind(request).join());
          uris.add(request.uri);
          auth.add(request.headers.value('Authorization'));
          request.response.statusCode = 204;
          await request.response.close();
        });
      });

      tearDown(() async {
        await server.close(force: true);
      });

      InfluxDbUploader uploaderFor(HttpServer s) => InfluxDbUploader(
        baseUrl: 'http://127.0.0.1:${s.port}',
        org: 'vlogger',
        bucket: 'telemetry',
        token: 'secret',
      );

      TelemetryReading reading(
        String pid,
        String name,
        double value,
        String unit,
        DateTime timestamp,
      ) => TelemetryReading(
        sessionId: 1,
        pidCode: pid,
        pidName: name,
        value: value,
        unit: unit,
        timestamp: timestamp,
      );

      test('writes one prometheus line per reading in the exact format', () async {
        final u = uploaderFor(server);
        final ok = await u.uploadReadings(
          vehicleId: 'bmw_m140i',
          readings: [
            reading(
              '0C',
              'Engine RPM',
              2450.0,
              'rpm',
              DateTime.utc(2026, 7, 9, 10, 0, 0),
            ),
            reading(
              '05',
              'Coolant Temperature',
              88.5,
              '°C',
              DateTime.utc(2026, 7, 9, 10, 0, 1, 250),
            ),
          ],
        );
        u.dispose();

        expect(ok, isTrue);
        expect(
          bodies.single,
          'prometheus,vehicle_id=bmw_m140i,pid=0C,metric_name=Engine\\ RPM,unit=rpm gauge=2450.0 1783591200000000000\n'
          'prometheus,vehicle_id=bmw_m140i,pid=05,metric_name=Coolant\\ Temperature,unit=°C gauge=88.5 1783591201250000000\n',
        );
      });

      test(
        'targets the v2 write API with ns precision and token auth',
        () async {
          final u = uploaderFor(server);
          await u.uploadReadings(
            vehicleId: 'lada_niva',
            readings: [
              reading('0D', 'Vehicle Speed', 0.0, 'km/h', DateTime.utc(2026)),
            ],
          );
          u.dispose();

          expect(uris.single.path, '/api/v2/write');
          expect(uris.single.queryParameters, {
            'org': 'vlogger',
            'bucket': 'telemetry',
            'precision': 'ns',
          });
          expect(auth.single, 'Token secret');
        },
      );

      test('escapes commas, equals signs and spaces in tag values', () async {
        final u = uploaderFor(server);
        await u.uploadReadings(
          vehicleId: 'car,1=a b',
          readings: [
            reading('42', 'A,B=C D', 14.1, 'V', DateTime.utc(2026, 1, 1)),
          ],
        );
        u.dispose();

        expect(
          bodies.single,
          'prometheus,vehicle_id=car\\,1\\=a\\ b,pid=42,metric_name=A\\,B\\=C\\ D,unit=V gauge=14.1 1767225600000000000\n',
        );
      });

      test('returns false on a non-2xx response', () async {
        await server.close(force: true);
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) async {
          await request.drain<void>();
          request.response.statusCode = 401;
          await request.response.close();
        });
        final u = uploaderFor(server);
        final ok = await u.uploadReadings(
          vehicleId: 'bmw_m140i',
          readings: [
            reading('0C', 'Engine RPM', 1.0, 'rpm', DateTime.utc(2026)),
          ],
        );
        u.dispose();
        expect(ok, isFalse);
      });
    });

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
