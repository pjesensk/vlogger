import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/data/datasources/simulator_elm327_datasource.dart';

void main() {
  group('SimulatorElm327Datasource', () {
    late SimulatorElm327Datasource simulator;

    setUp(() {
      simulator = SimulatorElm327Datasource(responseDelayMs: 5);
    });

    tearDown(() async {
      if (simulator.isConnected) {
        await simulator.disconnect();
      }
      simulator.dispose();
    });

    /// Helper: send command and get first response from stream.
    Future<String> sendAndReceive(String command) async {
      final future = simulator.incomingData.first;
      await simulator.send(command);
      return future;
    }

    test('isConnected is false initially', () {
      expect(simulator.isConnected, false);
    });

    test('connectedAddress is empty when not connected', () {
      expect(simulator.connectedAddress, '');
    });

    test('connect sets isConnected to true', () async {
      await simulator.connect('00:00:00:00:00:01');
      expect(simulator.isConnected, true);
    });

    test('connectedAddress returns address when connected', () async {
      await simulator.connect('00:00:00:00:00:01');
      expect(simulator.connectedAddress, '00:00:00:00:00:01');
    });

    test('disconnect sets isConnected to false', () async {
      await simulator.connect('00:00:00:00:00:01');
      await simulator.disconnect();
      expect(simulator.isConnected, false);
    });

    test('disconnect clears connectedAddress', () async {
      await simulator.connect('00:00:00:00:00:01');
      await simulator.disconnect();
      expect(simulator.connectedAddress, '');
    });

    test('discoverDevices emits simulated OBD device', () async {
      final devices = await simulator.discoverDevices().toList();
      expect(devices, isNotEmpty);
      expect(devices.first.name, 'OBD-SIM');
      expect(devices.first.address, '00:00:00:00:00:01');
      expect(devices.first.isBonded, true);
    });

    test('send throws StateError when not connected', () async {
      expect(
        () => simulator.send('ATZ'),
        throwsA(isA<StateError>()),
      );
    });

    group('ELM327 AT commands', () {
      setUp(() async {
        await simulator.connect('00:00:00:00:00:01');
      });

      test('ATZ returns ELM327 identification', () async {
        final response = await sendAndReceive('ATZ');
        expect(response, contains('ELM327'));
      });

      test('ATE0 returns OK', () async {
        final response = await sendAndReceive('ATE0');
        expect(response, 'OK');
      });

      test('ATE1 returns OK', () async {
        final response = await sendAndReceive('ATE1');
        expect(response, 'OK');
      });

      test('ATL0 returns OK', () async {
        final response = await sendAndReceive('ATL0');
        expect(response, 'OK');
      });

      test('ATS0 returns OK', () async {
        final response = await sendAndReceive('ATS0');
        expect(response, 'OK');
      });

      test('ATSP0 returns OK', () async {
        final response = await sendAndReceive('ATSP0');
        expect(response, 'OK');
      });

      test('ATH0 returns OK', () async {
        final response = await sendAndReceive('ATH0');
        expect(response, 'OK');
      });

      test('ATH1 returns OK', () async {
        final response = await sendAndReceive('ATH1');
        expect(response, 'OK');
      });

      test('unknown AT command returns OK', () async {
        final response = await sendAndReceive('ATXYZ');
        expect(response, 'OK');
      });
    });

    group('OBD-II PID queries (BMW profile)', () {
      setUp(() async {
        simulator.selectedProfile = 'bmw_m140i.yaml';
        await simulator.connect('00:00:00:00:00:01');
        // Initialize like real connection flow
        await sendAndReceive('ATZ');
        await sendAndReceive('ATE0');
        await sendAndReceive('ATSP0');
      });

      test('010C returns RPM data', () async {
        final response = await sendAndReceive('010C');
        expect(response, startsWith('41 0C'));
      });

      test('010D returns speed data', () async {
        final response = await sendAndReceive('010D');
        expect(response, startsWith('41 0D'));
      });

      test('0105 returns coolant temp data', () async {
        final response = await sendAndReceive('0105');
        expect(response, startsWith('41 05'));
      });

      test('0142 returns battery voltage data', () async {
        final response = await sendAndReceive('0142');
        expect(response, startsWith('41 42'));
      });

      test('010B returns intake manifold pressure', () async {
        final response = await sendAndReceive('010B');
        expect(response, startsWith('41 0B'));
      });

      test('0104 returns engine load', () async {
        final response = await sendAndReceive('0104');
        expect(response, startsWith('41 04'));
      });

      test('010F returns intake air temperature', () async {
        final response = await sendAndReceive('010F');
        expect(response, startsWith('41 0F'));
      });

      test('0111 returns throttle position', () async {
        final response = await sendAndReceive('0111');
        expect(response, startsWith('41 11'));
      });

      test('unsupported PID returns NO DATA', () async {
        final response = await sendAndReceive('01FF');
        expect(response, 'NO DATA');
      });
    });

    group('OBD-II PID queries (Lada profile)', () {
      setUp(() async {
        simulator.selectedProfile = 'lada_niva.yaml';
        await simulator.connect('00:00:00:00:00:01');
        await sendAndReceive('ATZ');
        await sendAndReceive('ATE0');
        await sendAndReceive('ATSP0');
      });

      test('010C returns RPM data for Lada', () async {
        final response = await sendAndReceive('010C');
        expect(response, startsWith('41 0C'));
      });

      test('010D returns speed data for Lada', () async {
        final response = await sendAndReceive('010D');
        expect(response, startsWith('41 0D'));
      });

      test('0105 returns coolant temp for Lada', () async {
        final response = await sendAndReceive('0105');
        expect(response, startsWith('41 05'));
      });
    });

    group('DTC commands', () {
      setUp(() async {
        await simulator.connect('00:00:00:00:00:01');
      });

      test('03 (read stored DTCs) returns DTC response', () async {
        final response = await sendAndReceive('03');
        // Should return either DTCs or NO DATA
        expect(
          response.startsWith('43') || response == 'NO DATA',
          true,
        );
      });

      test('07 (read pending DTCs) returns response', () async {
        final response = await sendAndReceive('07');
        expect(
          response.startsWith('47') || response == 'NO DATA',
          true,
        );
      });

      test('04 (clear DTCs) returns success', () async {
        final response = await sendAndReceive('04');
        expect(response, '44');
      });
    });

    group('Profile selection', () {
      test('vehicleId derived from profile name', () {
        simulator.selectedProfile = 'bmw_m140i.yaml';
        expect(simulator.vehicleId, 'bmw_m140i');
      });

      test('vehicleId for lada profile', () {
        simulator.selectedProfile = 'lada_niva.yaml';
        expect(simulator.vehicleId, 'lada_niva');
      });
    });

    group('Multiple queries simulate trip progression', () {
      setUp(() async {
        simulator.selectedProfile = 'bmw_m140i.yaml';
        await simulator.connect('00:00:00:00:00:01');
        await sendAndReceive('ATZ');
        await sendAndReceive('ATE0');
        await sendAndReceive('ATSP0');
      });

      test('multiple PID queries work in sequence', () async {
        final rpm = await sendAndReceive('010C');
        final speed = await sendAndReceive('010D');
        final coolant = await sendAndReceive('0105');

        expect(rpm, startsWith('41 0C'));
        expect(speed, startsWith('41 0D'));
        expect(coolant, startsWith('41 05'));
      });
    });
  });
}
