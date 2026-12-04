/// Integration test: Full OBD flow with mock BT adapter.
///
/// Task: G.1b (from A.10)
/// Verifies: AC-1 (Full connection → init → DTC read → telemetry → disconnect flow)
///
/// This test exercises the complete data path:
///   App → BluetoothRepository → OBD Repository → DTC/Telemetry operations
/// Using TcpElm327DatasourceImpl against an in-process fake ELM327 server.
import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/dtc_parser.dart';
import 'package:vlogger_app/core/utils/pid_parser.dart';
import 'package:vlogger_app/data/datasources/tcp_elm327_datasource_impl.dart';
import 'package:vlogger_app/data/repositories/bluetooth_repository_impl.dart';
import 'package:vlogger_app/data/repositories/obd_repository_impl.dart';
import 'package:vlogger_app/domain/entities/connection_state.dart';

import '../support/fake_elm327_server.dart';

void main() {
  late FakeElm327Server server;
  late TcpElm327DatasourceImpl adapter;
  late BluetoothRepositoryImpl btRepo;
  late ObdRepositoryImpl obdRepo;
  late String address;

  setUp(() async {
    server = await FakeElm327Server.start();
    address = server.endpoint;
    adapter = TcpElm327DatasourceImpl(endpoint: address);
    btRepo = BluetoothRepositoryImpl(adapter);
    obdRepo = ObdRepositoryImpl(btRepo);
  });

  tearDown(() async {
    btRepo.dispose();
    adapter.dispose();
    await server.stop();
  });

  group('AC-1: Full OBD Connection Flow', () {
    test(
      'complete flow: discover → connect → init → query → disconnect',
      () async {
        // 1. Discover devices
        final discoverResult = await btRepo.discoverDevices();
        expect(discoverResult.isRight(), isTrue);
        final devices = discoverResult.getOrElse((_) => []);
        expect(devices, isNotEmpty);
        expect(devices[0].address, address);

        // 2. Connect to device (triggers ELM327 init sequence)
        final connectResult = await btRepo.connect(devices[0].address);
        expect(connectResult.isRight(), isTrue);
        expect(btRepo.isConnected, isTrue);
        expect(btRepo.currentState, BtConnectionState.connected);

        // 3. Send a raw PID query (RPM)
        final rpmResult = await btRepo.sendCommand('010C');
        expect(rpmResult.isRight(), isTrue);
        final rpmResponse = rpmResult.getOrElse((_) => '');
        // The adapter may return space-separated hex (e.g., "41 0C 0B F4")
        final rpmNormalized = rpmResponse.replaceAll(' ', '');
        expect(rpmNormalized, startsWith('410C'));
        expect(
          rpmNormalized.length,
          greaterThanOrEqualTo(8),
        ); // "410C" + 4 hex chars

        // 4. Parse RPM response (extractDataBytes expects cleaned/normalized input)
        final rpmBytes = PidParser.extractDataBytes(rpmNormalized, '0C');
        expect(rpmBytes, isNotNull);
        final rpmValue = PidParser.evaluateFormula('(A*256+B)/4', rpmBytes!);
        expect(rpmValue, isNotNull);
        expect(rpmValue!, greaterThan(0));
        expect(rpmValue, lessThan(8000));

        // 5. Read DTCs
        final dtcResult = await btRepo.sendCommand('03');
        expect(dtcResult.isRight(), isTrue);
        final dtcResponse = dtcResult.getOrElse((_) => '');
        // The adapter returns DTCs — parse them
        final dtcs = DtcParser.parseStoredDtcs(dtcResponse);
        expect(dtcs, isNotNull);

        // 6. Read pending DTCs
        final pendingResult = await btRepo.sendCommand('07');
        expect(pendingResult.isRight(), isTrue);

        // 7. Query vehicle speed
        final speedResult = await btRepo.sendCommand('010D');
        expect(speedResult.isRight(), isTrue);
        final speedResponse = speedResult.getOrElse((_) => '');
        expect(speedResponse.replaceAll(' ', ''), startsWith('410D'));

        // 8. Query coolant temperature
        final coolantResult = await btRepo.sendCommand('0105');
        expect(coolantResult.isRight(), isTrue);
        final coolantResponse = coolantResult.getOrElse((_) => '');
        expect(coolantResponse.replaceAll(' ', ''), startsWith('4105'));

        // 9. Disconnect
        final disconnectResult = await btRepo.disconnect();
        expect(disconnectResult.isRight(), isTrue);
        expect(btRepo.isConnected, isFalse);
        expect(btRepo.currentState, BtConnectionState.disconnected);
      },
    );

    test('DTC read returns valid parsed codes', () async {
      // Connect
      await btRepo.connect(address);
      expect(btRepo.isConnected, isTrue);

      // Read stored DTCs through OBD repository
      final dtcResult = await obdRepo.readStoredDtcs();
      expect(dtcResult.isRight(), isTrue);

      final dtcs = dtcResult.getOrElse((_) => []);
      // The adapter should return at least 1 DTC
      expect(dtcs, isNotEmpty);
      // Each DTC should have valid format (P/C/B/U + 4 digits)
      for (final dtc in dtcs) {
        expect(dtc.code, matches(RegExp(r'^[PCBU]\d{4}$')));
        expect(dtc.category, isNotNull);
      }

      await btRepo.disconnect();
    });

    test('DTC clear succeeds', () async {
      await btRepo.connect(address);

      // Clear DTCs
      final clearResult = await obdRepo.clearDtcs();
      expect(clearResult.isRight(), isTrue);

      await btRepo.disconnect();
    });

    test('multiple PID queries in sequence (simulating polling)', () async {
      await btRepo.connect(address);

      final pids = ['010C', '010D', '0105', '0111', '0110'];
      final responses = <String, String>{};

      for (final pid in pids) {
        final result = await btRepo.sendCommand(pid);
        expect(result.isRight(), isTrue);
        responses[pid] = result.getOrElse((_) => '');
      }

      // Verify all responses are valid OBD responses (normalize spaces)
      expect(responses['010C']!.replaceAll(' ', ''), startsWith('410C'));
      expect(responses['010D']!.replaceAll(' ', ''), startsWith('410D'));
      expect(responses['0105']!.replaceAll(' ', ''), startsWith('4105'));
      expect(responses['0111']!.replaceAll(' ', ''), startsWith('4111'));
      expect(responses['0110']!.replaceAll(' ', ''), startsWith('4110'));

      await btRepo.disconnect();
    });

    test('state transitions are emitted correctly during full flow', () async {
      final states = <BtConnectionState>[];
      btRepo.connectionState.listen(states.add);

      // Discovery
      await btRepo.discoverDevices();

      // Connect
      await btRepo.connect(address);

      // Disconnect
      await btRepo.disconnect();

      // Verify state sequence includes all expected transitions
      expect(states, contains(BtConnectionState.scanning));
      expect(states, contains(BtConnectionState.connecting));
      expect(states, contains(BtConnectionState.initializing));
      expect(states, contains(BtConnectionState.connected));
      expect(states, contains(BtConnectionState.disconnected));
    });

    test('handles NO DATA response gracefully for unsupported PIDs', () async {
      await btRepo.connect(address);

      // Query a PID that the fake adapter does not support
      final result = await btRepo.sendCommand('01FF');
      expect(result.isRight(), isTrue);
      final response = result.getOrElse((_) => '');
      expect(response, contains('NO DATA'));

      await btRepo.disconnect();
    });
  });

  group('AC-1: Error Recovery', () {
    test('sendCommand fails gracefully when not connected', () async {
      final result = await btRepo.sendCommand('010C');
      expect(result.isLeft(), isTrue);
    });

    test('disconnect when already disconnected is safe', () async {
      final result = await btRepo.disconnect();
      expect(result.isRight(), isTrue);
    });
  });
}
