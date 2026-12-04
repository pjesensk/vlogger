/// Integration test: SimHub simulator → frontend acquisition → InfluxDB.
///
/// Verifies: FR-PROD-014, AC-PROD-016
///
/// This is the only source of simulated telemetry in the repository. It drives
/// the real frontend path that a car would drive:
///
///   SimHub ELM327 TCP → TcpElm327DatasourceImpl → BluetoothRepositoryImpl →
///   TelemetryRepositoryImpl (Drift, in memory) → InfluxDbUploader → InfluxDB
///
/// It then reads the records back from InfluxDB and asserts that each one has
/// the single record schema (measurement `prometheus`, field `gauge`, tags
/// `vehicle_id`, `pid`, `metric_name`, `unit`) and that every `(pid,
/// metric_name, unit)` triple comes from the vehicle profile.
///
/// SimHub never talks to the backend: only the frontend writes to InfluxDB.
///
/// The test needs a running stack, so it is skipped unless the environment is
/// set (see `backend/test/simhub-e2e.sh`, which sets it):
///
///   SIMHUB_ENDPOINT   host:port of a SimHub instance, e.g. 127.0.0.1:35001
///   INFLUXDB_URL      e.g. http://localhost:8086
///   INFLUXDB_TOKEN    write+read token
///   SIMHUB_PROFILE    optional, profile asset file (default bmw_m140i.yaml)
///   INFLUXDB_ORG      optional (default vlogger)
///   INFLUXDB_BUCKET   optional (default telemetry)
///   SIMHUB_CAPTURE_SECONDS  optional (default 10)
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/vehicle_profile_loader.dart';
import 'package:vlogger_app/data/datasources/influxdb_uploader.dart';
import 'package:vlogger_app/data/datasources/local_db/app_database.dart';
import 'package:vlogger_app/data/datasources/tcp_elm327_datasource_impl.dart';
import 'package:vlogger_app/data/repositories/bluetooth_repository_impl.dart';
import 'package:vlogger_app/data/repositories/telemetry_repository_impl.dart';

String? _env(String name) {
  final value = Platform.environment[name];
  return (value == null || value.isEmpty) ? null : value;
}

/// Runs a Flux query and returns the rows of the annotated CSV response.
///
/// Tag values in the shipped profiles contain no commas or quotes, so a plain
/// split is sufficient; an unexpected quote fails the test loudly.
Future<List<Map<String, String>>> _queryRows({
  required String url,
  required String org,
  required String token,
  required String flux,
}) async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(
      Uri.parse('$url/api/v2/query?org=$org'),
    );
    request.headers.set('Authorization', 'Token $token');
    request.headers.set('Content-Type', 'application/vnd.flux');
    request.headers.set('Accept', 'application/csv');
    request.write(flux);
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    expect(response.statusCode, 200, reason: 'InfluxDB query failed: $body');

    final rows = <Map<String, String>>[];
    List<String>? header;
    for (final line in const LineSplitter().convert(body)) {
      if (line.isEmpty) {
        header = null; // a blank line separates result tables
        continue;
      }
      if (line.startsWith('#')) continue; // annotation rows
      expect(line.contains('"'), isFalse, reason: 'unexpected quoting: $line');
      final cells = line.split(',');
      if (header == null) {
        header = cells;
        continue;
      }
      rows.add({
        for (var i = 0; i < header.length && i < cells.length; i++)
          header[i]: cells[i],
      });
    }
    return rows;
  } finally {
    client.close(force: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final endpoint = _env('SIMHUB_ENDPOINT');
  final influxUrl = _env('INFLUXDB_URL');
  final token = _env('INFLUXDB_TOKEN');
  final configured = endpoint != null && influxUrl != null && token != null;

  final profileFile = _env('SIMHUB_PROFILE') ?? 'bmw_m140i.yaml';
  final org = _env('INFLUXDB_ORG') ?? 'vlogger';
  final bucket = _env('INFLUXDB_BUCKET') ?? 'telemetry';
  final captureSeconds =
      int.tryParse(_env('SIMHUB_CAPTURE_SECONDS') ?? '') ?? 10;

  setUpAll(() {
    // The test binding stubs HTTP with a 400 responder. This test needs the
    // real network.
    HttpOverrides.global = null;
  });

  test(
    'SimHub readings are stored in InfluxDB with the single record schema',
    () async {
      final profile = await VehicleProfileLoader().loadProfile(profileFile);
      final vehicleId = profileFile.replaceAll('.yaml', '');
      final profilePids = {
        for (final p in [...profile.standardPids, ...profile.extendedPids])
          p.pid: (name: p.name, unit: p.unit),
      };
      final started = DateTime.now().toUtc();

      // Acquisition: the same path as a physical adapter.
      final adapter = TcpElm327DatasourceImpl(endpoint: endpoint!);
      final bt = BluetoothRepositoryImpl(adapter);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final telemetry = TelemetryRepositoryImpl(btRepository: bt, database: db);
      final uploader = InfluxDbUploader(
        baseUrl: influxUrl!,
        org: org,
        bucket: bucket,
        token: token!,
      );

      try {
        final connect = await bt.connect(endpoint);
        expect(connect.isRight(), isTrue, reason: 'cannot reach SimHub');

        final session = (await telemetry.startSession(
          profile: profile,
          frequencyHz: 2,
          pidsToLog: profile.standardPids,
        )).getOrElse((f) => fail('startSession failed: $f'));

        await Future<void>.delayed(Duration(seconds: captureSeconds));

        await telemetry.stopSession(session.id!);
        await telemetry.flushBuffer();
        final readings = (await telemetry.getSessionReadings(
          session.id!,
        )).getOrElse((f) => fail('getSessionReadings failed: $f'));
        expect(readings, isNotEmpty, reason: 'SimHub produced no readings');

        // Upload: the same call the app makes.
        final uploaded = await uploader.uploadReadings(
          vehicleId: vehicleId,
          readings: readings,
        );
        expect(uploaded, isTrue, reason: 'upload to InfluxDB failed');

        // Read back and check the schema.
        final since = started.subtract(const Duration(minutes: 1));
        final rows = await _queryRows(
          url: influxUrl,
          org: org,
          token: token,
          flux:
              '''
from(bucket: "$bucket")
  |> range(start: ${since.toIso8601String()})
  |> filter(fn: (r) => r.vehicle_id == "$vehicleId")
  |> group(columns: ["_measurement", "_field", "pid", "metric_name", "unit", "vehicle_id"])
  |> count()
''',
        );
        expect(rows, isNotEmpty, reason: 'no records stored for $vehicleId');

        final storedPids = <String>{};
        for (final row in rows) {
          expect(row['_measurement'], 'prometheus', reason: '$row');
          expect(row['_field'], 'gauge', reason: '$row');
          expect(row['vehicle_id'], vehicleId, reason: '$row');
          final pid = row['pid']!;
          expect(
            RegExp(r'^[0-9A-F]{2}$').hasMatch(pid),
            isTrue,
            reason: 'pid must be two upper-case hex digits: $row',
          );
          final expected = profilePids[pid];
          expect(expected, isNotNull, reason: 'pid $pid is not in the profile');
          expect(row['metric_name'], expected!.name, reason: '$row');
          expect(row['unit'], expected.unit, reason: '$row');
          storedPids.add(pid);
        }

        // Everything the frontend captured reached the backend store.
        expect(storedPids, readings.map((r) => r.pidCode).toSet());
      } finally {
        uploader.dispose();
        await bt.disconnect();
        telemetry.dispose();
        bt.dispose();
        adapter.dispose();
        await db.close();
      }
    },
    skip: configured
        ? null
        : 'Set SIMHUB_ENDPOINT, INFLUXDB_URL and INFLUXDB_TOKEN '
              '(see backend/test/simhub-e2e.sh)',
    timeout: Timeout(Duration(seconds: captureSeconds + 60)),
  );
}
