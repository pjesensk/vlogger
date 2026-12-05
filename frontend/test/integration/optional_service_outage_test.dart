/// Integration test: core telemetry does not depend on optional services.
///
/// Verifies: R1-S05 criterion 1 — FR-R1-006, AC-R1-001, AC-R1-008, EC-R1-001.
///
/// The optional service here is the HTTP endpoint that manual upload uses (a
/// local HTTP server standing in for the backend store). The source is an
/// in-process fake ELM327 adapter with known, synthetic readings.
///
///   fake ELM327 (TCP) → TcpElm327DatasourceImpl → BluetoothRepositoryImpl →
///   TelemetryRepositoryImpl → Drift file database → restart → read back
library;

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/pid_parser.dart';
import 'package:vlogger_app/data/datasources/influxdb_uploader.dart';
import 'package:vlogger_app/data/datasources/local_db/app_database.dart';
import 'package:vlogger_app/data/datasources/tcp_elm327_datasource_impl.dart';
import 'package:vlogger_app/data/repositories/bluetooth_repository_impl.dart';
import 'package:vlogger_app/data/repositories/telemetry_repository_impl.dart';
import 'package:vlogger_app/domain/entities/vehicle_profile.dart';
import 'package:vlogger_app/presentation/providers/telemetry_providers.dart';
import 'package:vlogger_app/presentation/screens/home/home_screen.dart';

import '../support/fake_elm327_server.dart';

/// Synthetic engine RPM frames: (0x0B*256 + 0xF4) / 4 = 765 and
/// (0x1A*256 + 0xF8) / 4 = 1726.
const String _rpmBefore = '41 0C 0B F4';
const String _rpmAfter = '41 0C 1A F8';
const double _valueBefore = 765;
const double _valueAfter = 1726;

final PidDefinition _rpm = PidDefinition(
  pid: '0C',
  name: 'Engine RPM',
  unit: 'rpm',
  formula: '(A*256+B)/4',
);

final VehicleProfile _profile = VehicleProfile(
  name: 'Synthetic Test Vehicle',
  standardPids: [_rpm],
  extendedPids: [],
);

/// Returns a base URL on loopback where nothing is listening.
Future<String> _unreachableUrl() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final port = server.port;
  await server.close(force: true);
  return 'http://127.0.0.1:$port';
}

Future<void> _waitUntil(
  Future<bool> Function() condition, {
  required String reason,
  Duration timeout = const Duration(seconds: 10),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  fail('Timed out waiting for: $reason');
}

Future<bool> _hasStoredValue(
  AppDatabase db,
  int sessionId,
  double value,
) async {
  final rows = await db.getReadings(sessionId, pidCode: '0C');
  return rows.any((r) => (r.value - value).abs() < 0.5);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // The test binding stubs HTTP; these tests need the real loopback network.
    HttpOverrides.global = null;
  });

  testWidgets('app launches with the optional upload endpoint down', (
    tester,
  ) async {
    // Nothing listens on port 1 of loopback: the optional endpoint is down.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          influxDbUrlProvider.overrideWith((ref) => 'http://127.0.0.1:1'),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );

    expect(find.text('VLogger'), findsWidgets);
    expect(find.text('Tap to connect'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('capture with optional services', () {
    late Directory tempDir;
    late FakeElm327Server server;
    late Map<String, String> overrides;
    late TcpElm327DatasourceImpl adapter;
    late BluetoothRepositoryImpl bt;
    late File dbFile;
    final openDatabases = <AppDatabase>[];

    AppDatabase openDb() {
      final db = AppDatabase.forTesting(NativeDatabase(dbFile));
      openDatabases.add(db);
      return db;
    }

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('vlogger_outage_');
      dbFile = File('${tempDir.path}/vlogger.sqlite');
      overrides = {'010C': _rpmBefore};
      server = await FakeElm327Server.start(overrides: overrides);
      adapter = TcpElm327DatasourceImpl(endpoint: server.endpoint);
      bt = BluetoothRepositoryImpl(adapter);
    });

    tearDown(() async {
      await bt.disconnect();
      bt.dispose();
      adapter.dispose();
      await server.stop();
      for (final db in openDatabases) {
        await db.close();
      }
      openDatabases.clear();
      await tempDir.delete(recursive: true);
    });

    test(
      'capture and storage work and survive restart with the optional '
      'service already down',
      () async {
        final downUrl = await _unreachableUrl();
        final uploader = InfluxDbUploader(
          baseUrl: downUrl,
          org: 'test',
          bucket: 'test',
          token: 'test-token-not-a-secret',
        );
        final db = openDb();
        final telemetry = TelemetryRepositoryImpl(
          btRepository: bt,
          database: db,
        );
        late final int sessionId;

        try {
          expect((await bt.connect(server.endpoint)).isRight(), isTrue);
          final live = <PidReading>[];
          final sub = telemetry.telemetryStream.listen(live.add);

          final session = (await telemetry.startSession(
            profile: _profile,
            frequencyHz: 10,
            pidsToLog: _profile.standardPids,
          )).getOrElse((f) => fail('startSession failed: $f'));
          sessionId = session.id!;

          await _waitUntil(
            () async => live.any((r) => (r.value - _valueBefore).abs() < 0.5),
            reason: 'live reading $_valueBefore',
          );
          await _waitUntil(
            () => _hasStoredValue(db, sessionId, _valueBefore),
            reason: 'stored reading $_valueBefore',
          );

          // The optional service is really unreachable.
          final readings = (await telemetry.getSessionReadings(
            sessionId,
          )).getOrElse((f) => fail('getSessionReadings failed: $f'));
          final uploaded = await uploader.uploadReadings(
            vehicleId: 'synthetic',
            readings: readings,
          );
          expect(uploaded, isFalse);

          await sub.cancel();
        } finally {
          uploader.dispose();
          telemetry.dispose();
        }

        // Restart: reopen the same database file with a new connection.
        await db.close();
        openDatabases.remove(db);
        final reopened = openDb();
        final sessions = await reopened.getAllSessions();
        expect(sessions, hasLength(1));
        expect(
          await _hasStoredValue(reopened, sessions.single.id, _valueBefore),
          isTrue,
        );
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test(
      'optional service lost mid-capture: new reading is live and '
      'retrievable after restart',
      () async {
        // Optional service reachable at the start of the run.
        final optional = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final optionalRequests = <String>[];
        final optionalSub = optional.listen((request) async {
          optionalRequests.add('${request.method} ${request.uri.path}');
          request.response.statusCode = 204;
          await request.response.close();
        });
        final optionalUrl = 'http://127.0.0.1:${optional.port}';

        final probe = HttpClient();
        final probeRequest = await probe.getUrl(
          Uri.parse('$optionalUrl/health'),
        );
        final probeResponse = await probeRequest.close();
        await probeResponse.drain<void>();
        probe.close(force: true);
        expect(optionalRequests, ['GET /health'], reason: 'service reachable');

        final uploader = InfluxDbUploader(
          baseUrl: optionalUrl,
          org: 'test',
          bucket: 'test',
          token: 'test-token-not-a-secret',
        );
        final db = openDb();
        final telemetry = TelemetryRepositoryImpl(
          btRepository: bt,
          database: db,
        );
        late final int sessionId;

        try {
          expect((await bt.connect(server.endpoint)).isRight(), isTrue);
          final live = <PidReading>[];
          final sub = telemetry.telemetryStream.listen(live.add);

          final session = (await telemetry.startSession(
            profile: _profile,
            frequencyHz: 10,
            pidsToLog: _profile.standardPids,
          )).getOrElse((f) => fail('startSession failed: $f'));
          sessionId = session.id!;

          await _waitUntil(
            () async => live.any((r) => (r.value - _valueBefore).abs() < 0.5),
            reason: 'live reading $_valueBefore before the outage',
          );

          // Outage: the optional service stops while capture is running.
          await optionalSub.cancel();
          await optional.close(force: true);

          // A known, distinct reading arrives after the outage.
          live.clear();
          overrides['010C'] = _rpmAfter;

          await _waitUntil(
            () async => live.any((r) => (r.value - _valueAfter).abs() < 0.5),
            reason: 'live reading $_valueAfter after the outage',
          );
          await _waitUntil(
            () => _hasStoredValue(db, sessionId, _valueAfter),
            reason: 'stored reading $_valueAfter after the outage',
          );
          expect(await _hasStoredValue(db, sessionId, _valueBefore), isTrue);

          // Capture never contacted the optional service.
          expect(optionalRequests, ['GET /health']);

          // Upload is a manual action and fails cleanly while the service is
          // down; the local data stays.
          final stored = (await telemetry.getSessionReadings(
            sessionId,
          )).getOrElse((f) => fail('getSessionReadings failed: $f'));
          final uploaded = await uploader.uploadReadings(
            vehicleId: 'synthetic',
            readings: stored,
          );
          expect(uploaded, isFalse);
          expect(await _hasStoredValue(db, sessionId, _valueAfter), isTrue);

          await sub.cancel();
        } finally {
          uploader.dispose();
          telemetry.dispose();
        }

        // Restart: a new database connection on the same file.
        await db.close();
        openDatabases.remove(db);
        final reopened = openDb();
        final retrieved = await reopened.getReadings(sessionId, pidCode: '0C');
        final values = retrieved.map((r) => r.value.round()).toSet();
        expect(values, containsAll(<int>[765, 1726]));
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );
  });
}
