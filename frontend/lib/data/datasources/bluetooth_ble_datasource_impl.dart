import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../core/utils/elm_response_framer.dart';
import 'bluetooth_datasource.dart';

/// Concrete implementation of [BluetoothDatasource] using flutter_blue_plus (BLE).
///
/// This class handles Bluetooth Low Energy communication with ELM327-based OBD
/// adapters like the Vgate iCar Pro BLE 4.0. These devices expose a GATT service
/// with TX/RX characteristics that emulate a serial port over BLE.
///
/// The ELM327 command/response protocol is identical to SPP — only the transport
/// layer differs (BLE GATT vs. Bluetooth Classic SPP).
///
/// Verifies: FR-101 (discover), FR-102 (BLE connection)
class BluetoothBleDatasourceImpl implements BluetoothDatasource {
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _txCharacteristic;
  BluetoothCharacteristic? _rxCharacteristic;

  final StreamController<String> _incomingController =
      StreamController<String>.broadcast();

  /// Accumulates incoming bytes until a complete response is received and
  /// cleans it up; shared with the TCP datasource.
  final ElmResponseFramer _framer = ElmResponseFramer();

  /// Subscription to the RX characteristic notifications.
  StreamSubscription<List<int>>? _notificationSubscription;

  /// Subscription to device connection state changes.
  StreamSubscription<BluetoothConnectionState>? _connectionStateSubscription;

  /// Known BLE UART service UUIDs used by OBD-II adapters.
  /// The implementation tries these in order, then falls back to scanning all services.
  static final List<Guid> _knownServiceUuids = [
    Guid('000018f0-0000-1000-8000-00805f9b34fb'), // Standard BLE OBD (0x18F0)
    Guid('0000fff0-0000-1000-8000-00805f9b34fb'), // Common ELM327 BLE
    Guid('e7810a71-73ae-499d-8c15-faa9aef0c3f2'), // Vgate iCar Pro legacy
  ];

  /// Known TX characteristic UUIDs (write commands here).
  static final List<Guid> _knownTxUuids = [
    Guid(
      '00002af1-0000-1000-8000-00805f9b34fb',
    ), // Standard BLE OBD TX (0x2AF1)
    Guid('0000fff1-0000-1000-8000-00805f9b34fb'),
    Guid('bef8d6c9-9c21-4c9e-b632-bd58c1009f9f'),
  ];

  /// Known RX characteristic UUIDs (receive responses via notify).
  static final List<Guid> _knownRxUuids = [
    Guid(
      '00002af0-0000-1000-8000-00805f9b34fb',
    ), // Standard BLE OBD RX (0x2AF0)
    Guid('0000fff2-0000-1000-8000-00805f9b34fb'),
    Guid('bef8d6c9-9c21-4c9e-b632-bd58c1009f9f'),
  ];

  @override
  Stream<BluetoothDeviceInfo> discoverDevices() async* {
    // Ensure Bluetooth is on
    final adapterState = await FlutterBluePlus.adapterState.first;
    print('[BLE-DEBUG] Adapter state: $adapterState');
    if (adapterState != BluetoothAdapterState.on) {
      throw StateError('Bluetooth not enabled. State: $adapterState');
    }

    // Yield already-bonded system devices
    yield* _yieldBondedDevices();

    // Bridge scan results into our async generator via StreamController.
    final controller = StreamController<BluetoothDeviceInfo>();
    final seenAddresses = <String>{};

    // Listen to scan results and forward unique devices
    final scanSubscription = FlutterBluePlus.onScanResults.listen((results) {
      for (final result in results) {
        final platformName = result.device.platformName;
        final advName = result.advertisementData.advName;
        final name = platformName.isNotEmpty ? platformName : advName;
        final addr = result.device.remoteId.str;
        print(
          '[BLE-DEBUG] Scan result: "$name" addr=$addr rssi=${result.rssi}',
        );
        if (name.isNotEmpty && !seenAddresses.contains(addr)) {
          seenAddresses.add(addr);
          controller.add(
            BluetoothDeviceInfo(name: name, address: addr, isBonded: false),
          );
        }
      }
    });

    // Listen to isScanning BEFORE starting so we catch the stop event.
    final isScanningSubscription = FlutterBluePlus.isScanning.listen((
      scanning,
    ) {
      print('[BLE-DEBUG] isScanning: $scanning');
      if (!scanning && !controller.isClosed) {
        print('[BLE-DEBUG] Scan done. Found ${seenAddresses.length} devices');
        controller.close();
      }
    });

    // Fire-and-forget: do NOT await (would block yield* below).
    print('[BLE-DEBUG] Starting BLE scan (10s timeout)...');
    // ignore: unawaited_futures
    FlutterBluePlus.startScan(
      timeout: const Duration(seconds: 10),
      androidUsesFineLocation: true,
    );

    // Yield results as they come in; stream closes when scan finishes
    yield* controller.stream;

    // Clean up subscriptions
    await scanSubscription.cancel();
    await isScanningSubscription.cancel();
    print('[BLE-DEBUG] discoverDevices() complete');
  }

  /// Yields bonded (already-connected) system devices.
  Stream<BluetoothDeviceInfo> _yieldBondedDevices() async* {
    final devices = await FlutterBluePlus.systemDevices([]);
    print('[BLE-DEBUG] Bonded devices: ${devices.length}');
    for (final device in devices) {
      print(
        '[BLE-DEBUG]   bonded: "${device.platformName}" [${device.remoteId.str}]',
      );
      yield BluetoothDeviceInfo(
        name: device.platformName.isNotEmpty ? device.platformName : 'Unknown',
        address: device.remoteId.str,
        isBonded: true,
      );
    }
  }

  @override
  Future<void> connect(String address) async {
    try {
      // Stop any ongoing scan
      await FlutterBluePlus.stopScan();

      // Get the device by address
      final device = BluetoothDevice.fromId(address);

      // Connect to the device
      await device.connect(
        timeout: const Duration(seconds: 10),
        autoConnect: false,
      );

      _connectedDevice = device;

      // Listen for connection state changes (for disconnect detection)
      _connectionStateSubscription = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _onDisconnected();
        }
      });

      // Request higher MTU for better throughput (default BLE MTU is 23 bytes).
      // Note: requestMtu is Android-only. On macOS/iOS, CoreBluetooth handles
      // MTU negotiation automatically (typically 185-512 bytes).
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await device.requestMtu(512);
      }

      // Discover services and find UART characteristics
      await _discoverUartService(device);

      // Subscribe to RX notifications
      if (_rxCharacteristic == null) {
        throw StateError(
          'Could not find RX characteristic on device. '
          'This may not be a compatible ELM327 BLE adapter.',
        );
      }

      await _rxCharacteristic!.setNotifyValue(true);
      _notificationSubscription = _rxCharacteristic!.onValueReceived.listen(
        _onDataReceived,
      );
    } catch (e) {
      await _cleanup();
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _connectedDevice?.disconnect();
    } finally {
      await _cleanup();
    }
  }

  @override
  Future<void> send(String data) async {
    if (_txCharacteristic == null || !isConnected) {
      throw StateError('Not connected to any BLE device');
    }

    // Clear the response buffer before sending a new command.
    // This prevents stale data from previous timed-out or interrupted
    // commands from being prepended to the new response.
    _framer.clear();

    // ELM327 expects commands terminated with carriage return
    final command = '$data\r';
    final bytes = utf8.encode(command);

    // Write to TX characteristic
    // Use writeWithoutResponse for speed if supported, otherwise use write with response
    await _txCharacteristic!.write(
      bytes,
      withoutResponse: _txCharacteristic!.properties.writeWithoutResponse,
    );
  }

  @override
  Stream<String> get incomingData => _incomingController.stream;

  @override
  bool get isConnected => _connectedDevice?.isConnected ?? false;

  @override
  String get connectedAddress => _connectedDevice?.remoteId.str ?? '';

  /// Discovers the BLE UART service and locates TX/RX characteristics.
  ///
  /// Discovers UART TX/RX characteristics using a multi-strategy approach:
  /// 1. Try known service UUIDs first
  /// 2. Try known characteristic UUIDs across all services
  /// 3. Heuristic scan for writable + notifiable pair
  Future<void> _discoverUartService(BluetoothDevice device) async {
    final services = await device.discoverServices();

    if (_tryKnownServiceUuids(services)) return;
    if (_tryKnownCharacteristicUuids(services)) return;
    _tryHeuristicDiscovery(services);
  }

  /// Strategy 1: Match against known UART service UUIDs.
  bool _tryKnownServiceUuids(List<BluetoothService> services) {
    for (final serviceUuid in _knownServiceUuids) {
      final service = services.where((s) => s.uuid == serviceUuid).firstOrNull;
      if (service != null) {
        _findCharacteristics(service);
        if (_txCharacteristic != null && _rxCharacteristic != null) {
          return true;
        }
      }
    }
    return false;
  }

  /// Strategy 2: Match known TX/RX characteristic UUIDs across all services.
  bool _tryKnownCharacteristicUuids(List<BluetoothService> services) {
    for (final service in services) {
      for (final char in service.characteristics) {
        if (_txCharacteristic == null &&
            _knownTxUuids.contains(char.uuid) &&
            (char.properties.write || char.properties.writeWithoutResponse)) {
          _txCharacteristic = char;
        }
        if (_rxCharacteristic == null &&
            _knownRxUuids.contains(char.uuid) &&
            char.properties.notify) {
          _rxCharacteristic = char;
        }
      }
      if (_txCharacteristic != null && _rxCharacteristic != null) {
        return true;
      }
    }
    return false;
  }

  /// Strategy 3: Heuristic — find any non-standard service with a
  /// writable + notifiable characteristic pair (for unknown ELM327 BLE clones).
  bool _tryHeuristicDiscovery(List<BluetoothService> services) {
    for (final service in services) {
      if (_isStandardBleService(service)) continue;

      BluetoothCharacteristic? candidateTx;
      BluetoothCharacteristic? candidateRx;

      for (final char in service.characteristics) {
        if (char.properties.write || char.properties.writeWithoutResponse) {
          candidateTx ??= char;
        }
        if (char.properties.notify || char.properties.indicate) {
          candidateRx ??= char;
        }
      }

      if (candidateTx != null && candidateRx != null) {
        _txCharacteristic = candidateTx;
        _rxCharacteristic = candidateRx;
        return true;
      }
    }
    return false;
  }

  /// Whether the service is a standard BLE service (Generic Access/Attribute).
  bool _isStandardBleService(BluetoothService service) {
    return service.uuid.str.startsWith('00001800') ||
        service.uuid.str.startsWith('00001801');
  }

  /// Finds TX and RX characteristics within a known UART service.
  void _findCharacteristics(BluetoothService service) {
    for (final char in service.characteristics) {
      // TX: writable characteristic (we write commands to this)
      if (char.properties.write || char.properties.writeWithoutResponse) {
        _txCharacteristic ??= char;
      }
      // RX: notifiable characteristic (we receive responses from this)
      if (char.properties.notify || char.properties.indicate) {
        _rxCharacteristic ??= char;
      }
    }
  }

  /// Handles incoming raw bytes from the BLE RX characteristic notifications.
  /// Accumulates data until the ELM327 prompt '>' is received,
  /// then emits each complete, cleaned response.
  void _onDataReceived(List<int> data) {
    final decoded = utf8.decode(data, allowMalformed: true);
    for (final response in _framer.add(decoded)) {
      // ignore: avoid_print
      print('[BLE-OBD] response: "$response"');
      _incomingController.add(response);
    }
  }

  /// Called when the BLE connection is lost unexpectedly.
  void _onDisconnected() {
    _cleanup();
    _incomingController.addError(StateError('Bluetooth connection lost'));
  }

  /// Cleans up all BLE resources.
  Future<void> _cleanup() async {
    _notificationSubscription?.cancel();
    _notificationSubscription = null;
    _connectionStateSubscription?.cancel();
    _connectionStateSubscription = null;
    _connectedDevice = null;
    _txCharacteristic = null;
    _rxCharacteristic = null;
    _framer.clear();
  }

  /// Dispose resources. Call when the datasource is no longer needed.
  void dispose() {
    _connectedDevice?.disconnect();
    _notificationSubscription?.cancel();
    _connectionStateSubscription?.cancel();
    _incomingController.close();
  }
}
