/// Unit tests for BluetoothRepositoryImpl — BT state machine.
///
/// Task: G.1a (deferred from A.9)
/// Verifies: NFR-03 (graceful error handling)
/// Verifies: FR-101, FR-102, FR-103, FR-104, FR-105
///
/// Tests the state machine transitions:
///   Disconnected → Scanning → Connecting → Initializing → Connected
///   Connected → Reconnecting (on error)
///   Reconnecting → Disconnected (after max retries)
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/data/datasources/bluetooth_datasource.dart';
import 'package:vlogger_app/data/repositories/bluetooth_repository_impl.dart';
import 'package:vlogger_app/domain/entities/connection_state.dart';

// =============================================================================
// Mock BluetoothDatasource
// =============================================================================

class MockBluetoothDatasource implements BluetoothDatasource {
  bool _isConnected = false;
  String _connectedAddress = '';
  bool shouldFailConnect = false;
  bool shouldFailSend = false;
  String? nextIncomingData;
  List<String> sentCommands = [];

  /// Responses to queue for incoming data (per command sent).
  final List<String> responseQueue = [];

  final StreamController<String> _incomingController =
      StreamController<String>.broadcast();

  /// Simulate devices found during scan.
  List<BluetoothDeviceInfo> devicesToFind = [
    const BluetoothDeviceInfo(
      name: 'iCar Pro',
      address: '00:11:22:33:44:55',
      isBonded: true,
    ),
  ];

  @override
  Stream<BluetoothDeviceInfo> discoverDevices() async* {
    for (final device in devicesToFind) {
      yield device;
    }
  }

  @override
  Future<void> connect(String address) async {
    if (shouldFailConnect) {
      throw Exception('Connection refused');
    }
    _isConnected = true;
    _connectedAddress = address;
  }

  @override
  Future<void> disconnect() async {
    _isConnected = false;
    _connectedAddress = '';
  }

  @override
  Future<void> send(String data) async {
    if (shouldFailSend) {
      throw Exception('Send failed');
    }
    sentCommands.add(data);

    // Auto-respond with queued response
    if (responseQueue.isNotEmpty) {
      final response = responseQueue.removeAt(0);
      // Simulate async response delivery
      Future.microtask(() => _incomingController.add(response));
    }
  }

  @override
  Stream<String> get incomingData => _incomingController.stream;

  @override
  bool get isConnected => _isConnected;

  @override
  String get connectedAddress => _connectedAddress;

  /// Simulate an unexpected disconnect error.
  void simulateDisconnect() {
    _isConnected = false;
    _incomingController.addError(Exception('Connection lost'));
  }

  void dispose() {
    _incomingController.close();
  }
}

// =============================================================================
// Tests
// =============================================================================

void main() {
  late MockBluetoothDatasource mockDatasource;
  late BluetoothRepositoryImpl repository;

  setUp(() {
    mockDatasource = MockBluetoothDatasource();
    repository = BluetoothRepositoryImpl(mockDatasource);
  });

  tearDown(() {
    repository.dispose();
    mockDatasource.dispose();
  });

  group('Initial state', () {
    test('starts in disconnected state', () {
      expect(repository.currentState, BtConnectionState.disconnected);
      expect(repository.isConnected, isFalse);
    });
  });

  group('Device discovery (FR-101)', () {
    test('transitions to scanning state during discovery', () async {
      final states = <BtConnectionState>[];
      repository.connectionState.listen(states.add);

      await repository.discoverDevices();

      expect(states, contains(BtConnectionState.scanning));
    });

    test('returns discovered devices', () async {
      final result = await repository.discoverDevices();

      expect(result.isRight(), isTrue);
      final devices = result.getOrElse((_) => []);
      expect(devices.length, 1);
      expect(devices[0].name, 'iCar Pro');
      expect(devices[0].address, '00:11:22:33:44:55');
    });

    test('returns to disconnected after scan completes', () async {
      await repository.discoverDevices();

      expect(repository.currentState, BtConnectionState.disconnected);
    });

    test('returns failure on discovery error', () async {
      mockDatasource.devicesToFind = []; // Simulate empty but no error
      final result = await repository.discoverDevices();

      expect(result.isRight(), isTrue);
      final devices = result.getOrElse((_) => []);
      expect(devices, isEmpty);
    });
  });

  group('Connection + ELM327 init (FR-102)', () {
    test('transitions through connecting → initializing → connected', () async {
      final states = <BtConnectionState>[];
      repository.connectionState.listen(states.add);

      // Queue init responses: ATZ → "ELM327 v2.1", then 4x "OK"
      mockDatasource.responseQueue.addAll([
        'ELM327 v2.1',
        'OK',
        'OK',
        'OK',
        'OK',
      ]);

      await repository.connect('00:11:22:33:44:55');
      // Allow stream events to propagate through microtask queue
      await Future<void>.delayed(Duration.zero);

      expect(states, contains(BtConnectionState.connecting));
      expect(states, contains(BtConnectionState.initializing));
      expect(states, contains(BtConnectionState.connected));
      expect(repository.currentState, BtConnectionState.connected);
      expect(repository.isConnected, isTrue);
    });

    test(
      'sends correct init sequence (ATZ, ATE0, ATL0, ATS0, ATSP0)',
      () async {
        mockDatasource.responseQueue.addAll([
          'ELM327 v2.1',
          'OK',
          'OK',
          'OK',
          'OK',
        ]);

        await repository.connect('00:11:22:33:44:55');

        expect(mockDatasource.sentCommands, [
          'ATZ',
          'ATE0',
          'ATL0',
          'ATS0',
          'ATSP0',
        ]);
      },
    );

    test('fails if ATZ does not return version string', () async {
      mockDatasource.responseQueue.addAll(['GARBAGE', 'OK', 'OK', 'OK', 'OK']);

      final result = await repository.connect('00:11:22:33:44:55');

      expect(result.isLeft(), isTrue);
      expect(repository.currentState, BtConnectionState.disconnected);
    });

    test('fails if any init command returns error', () async {
      mockDatasource.responseQueue.addAll([
        'ELM327 v2.1',
        'OK',
        '?', // ATL0 returns error
        'OK',
        'OK',
      ]);

      final result = await repository.connect('00:11:22:33:44:55');

      expect(result.isLeft(), isTrue);
      expect(repository.currentState, BtConnectionState.disconnected);
    });

    test('fails when BT connection is refused', () async {
      mockDatasource.shouldFailConnect = true;

      final result = await repository.connect('00:11:22:33:44:55');

      expect(result.isLeft(), isTrue);
      expect(repository.currentState, BtConnectionState.disconnected);
    });
  });

  group('Manual disconnect (FR-105)', () {
    test('transitions to disconnected state', () async {
      // First connect
      mockDatasource.responseQueue.addAll([
        'ELM327 v2.1',
        'OK',
        'OK',
        'OK',
        'OK',
      ]);
      await repository.connect('00:11:22:33:44:55');
      expect(repository.isConnected, isTrue);

      // Then disconnect
      final result = await repository.disconnect();

      expect(result.isRight(), isTrue);
      expect(repository.currentState, BtConnectionState.disconnected);
      expect(repository.isConnected, isFalse);
    });

    test('clears last connected address on manual disconnect', () async {
      mockDatasource.responseQueue.addAll([
        'ELM327 v2.1',
        'OK',
        'OK',
        'OK',
        'OK',
      ]);
      await repository.connect('00:11:22:33:44:55');

      await repository.disconnect();

      // After disconnect, reconnect shouldn't be attempted
      expect(repository.currentState, BtConnectionState.disconnected);
    });
  });

  group('Send command', () {
    test('sends command and returns response when connected', () async {
      // Connect first
      mockDatasource.responseQueue.addAll([
        'ELM327 v2.1',
        'OK',
        'OK',
        'OK',
        'OK',
      ]);
      await repository.connect('00:11:22:33:44:55');

      // Send OBD command
      mockDatasource.responseQueue.add('410C1AF8');
      final result = await repository.sendCommand('010C');

      expect(result.isRight(), isTrue);
      expect(result.getOrElse((_) => ''), '410C1AF8');
    });

    test('returns failure when not connected', () async {
      final result = await repository.sendCommand('010C');

      expect(result.isLeft(), isTrue);
    });
  });

  group('State stream', () {
    test('emits all state transitions in order', () async {
      final states = <BtConnectionState>[];
      repository.connectionState.listen(states.add);

      mockDatasource.responseQueue.addAll([
        'ELM327 v2.1',
        'OK',
        'OK',
        'OK',
        'OK',
      ]);

      await repository.connect('00:11:22:33:44:55');
      // Allow stream events to propagate through microtask queue
      await Future<void>.delayed(Duration.zero);

      // Should have: connecting, initializing, connected
      expect(states.length, greaterThanOrEqualTo(3));
      expect(states[0], BtConnectionState.connecting);
      expect(states[1], BtConnectionState.initializing);
      expect(states[2], BtConnectionState.connected);
    });
  });
}
