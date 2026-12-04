/// Performance test: PID query latency verification.
///
/// Task: G.1d (from C.15)
/// Verifies: NFR-01 (< 100ms per PID query round-trip)
/// Verifies: AC-3 (Real-time logging at ≥5 Hz)
///
/// Uses TcpElm327DatasourceImpl against a loopback fake ELM327 server to
/// measure the software path latency (excluding real adapter transport
/// latency, which adds ~20-50ms).
/// The software path must be < 50ms to leave headroom for BT transport.
import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/pid_parser.dart';
import 'package:vlogger_app/data/datasources/tcp_elm327_datasource_impl.dart';
import 'package:vlogger_app/data/repositories/bluetooth_repository_impl.dart';

import '../support/fake_elm327_server.dart';

void main() {
  late FakeElm327Server server;
  late TcpElm327DatasourceImpl adapter;
  late BluetoothRepositoryImpl btRepo;

  setUp(() async {
    server = await FakeElm327Server.start();
    adapter = TcpElm327DatasourceImpl(endpoint: server.endpoint);
    btRepo = BluetoothRepositoryImpl(adapter);
    await btRepo.connect(server.endpoint);
  });

  tearDown(() async {
    btRepo.dispose();
    adapter.dispose();
    await server.stop();
  });

  group('NFR-01: PID Query Latency < 100ms', () {
    test('single PID query completes within 100ms', () async {
      final sw = Stopwatch()..start();
      final result = await btRepo.sendCommand('010C');
      sw.stop();

      expect(result.isRight(), isTrue);
      expect(
        sw.elapsedMilliseconds,
        lessThan(100),
        reason:
            'Single PID query took ${sw.elapsedMilliseconds}ms (limit: 100ms)',
      );
    });

    test('average PID query latency over 100 queries < 50ms', () async {
      final latencies = <int>[];

      for (int i = 0; i < 100; i++) {
        final sw = Stopwatch()..start();
        await btRepo.sendCommand('010C');
        sw.stop();
        latencies.add(sw.elapsedMicroseconds);
      }

      final avgMicros = latencies.reduce((a, b) => a + b) / latencies.length;
      final avgMs = avgMicros / 1000;

      // Software path should be well under 50ms (loopback fake server)
      expect(
        avgMs,
        lessThan(50),
        reason:
            'Average query latency: ${avgMs.toStringAsFixed(2)}ms (limit: 50ms)',
      );

      // No single query should exceed 100ms
      final maxMs = latencies.reduce((a, b) => a > b ? a : b) / 1000;
      expect(
        maxMs,
        lessThan(100),
        reason:
            'Max query latency: ${maxMs.toStringAsFixed(2)}ms (limit: 100ms)',
      );
    });

    test(
      'full PID parse cycle (query + parse) completes within 100ms',
      () async {
        final sw = Stopwatch()..start();

        // Query
        final result = await btRepo.sendCommand('010C');
        final response = result.getOrElse((_) => '');

        // Parse (normalize spaces from the adapter response)
        final bytes = PidParser.extractDataBytes(
          response.replaceAll(' ', ''),
          '0C',
        );
        final value = PidParser.evaluateFormula('(A*256+B)/4', bytes ?? []);

        sw.stop();

        expect(value, isNotNull);
        expect(
          sw.elapsedMilliseconds,
          lessThan(100),
          reason:
              'Query + parse took ${sw.elapsedMilliseconds}ms (limit: 100ms)',
        );
      },
    );
  });

  group('AC-3: Sustained Polling at 5 Hz', () {
    test('5 PIDs can be queried within 200ms (5 Hz budget)', () async {
      final pids = ['010C', '010D', '0105', '0111', '0110'];

      final sw = Stopwatch()..start();
      for (final pid in pids) {
        await btRepo.sendCommand(pid);
      }
      sw.stop();

      // At 5 Hz, we have 200ms per cycle to query all PIDs
      expect(
        sw.elapsedMilliseconds,
        lessThan(200),
        reason:
            '5 PID queries took ${sw.elapsedMilliseconds}ms (budget: 200ms for 5 Hz)',
      );
    });

    test('10 Hz polling with 3 PIDs stays within budget (100ms)', () async {
      final pids = ['010C', '010D', '0105'];

      final sw = Stopwatch()..start();
      for (final pid in pids) {
        await btRepo.sendCommand(pid);
      }
      sw.stop();

      // At 10 Hz, budget is 100ms per cycle
      expect(
        sw.elapsedMilliseconds,
        lessThan(100),
        reason:
            '3 PID queries took ${sw.elapsedMilliseconds}ms (budget: 100ms for 10 Hz)',
      );
    });

    test('sustained polling for 5 seconds maintains throughput', () async {
      final pids = ['010C', '010D', '0105'];
      int cycleCount = 0;
      final startTime = DateTime.now();

      // Run for 5 seconds
      while (DateTime.now().difference(startTime).inSeconds < 5) {
        for (final pid in pids) {
          await btRepo.sendCommand(pid);
        }
        cycleCount++;
      }

      final elapsed = DateTime.now().difference(startTime).inMilliseconds;
      final achievedHz = (cycleCount * 1000) / elapsed;

      // Should achieve at least 5 Hz (3 PIDs per cycle)
      expect(
        achievedHz,
        greaterThan(5.0),
        reason: 'Achieved ${achievedHz.toStringAsFixed(1)} Hz (minimum: 5 Hz)',
      );
    });
  });

  group('NFR-05: Storage Efficiency', () {
    test('formula evaluation is fast (< 1ms per evaluation)', () {
      final sw = Stopwatch()..start();

      for (int i = 0; i < 1000; i++) {
        PidParser.evaluateFormula('(A*256+B)/4', [0x1A, 0xF8]);
      }

      sw.stop();
      final avgMicros = sw.elapsedMicroseconds / 1000;

      expect(
        avgMicros,
        lessThan(1000),
        reason:
            'Average formula evaluation: ${avgMicros.toStringAsFixed(1)}μs (limit: 1000μs)',
      );
    });
  });
}
