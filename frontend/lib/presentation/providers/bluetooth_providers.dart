import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../data/datasources/bluetooth_ble_datasource_impl.dart';
import '../../data/datasources/bluetooth_datasource.dart';
import '../../data/datasources/tcp_elm327_datasource_impl.dart';
import '../../data/datasources/websocket_elm327_datasource_impl.dart';
import '../../data/repositories/bluetooth_repository_impl.dart';
import '../../domain/entities/connection_state.dart';
import '../../domain/repositories/bluetooth_repository.dart';
import '../../domain/usecases/connect_obd.dart';
import '../../domain/usecases/disconnect_obd.dart';
import '../../domain/usecases/discover_devices.dart';

// --- Data Layer Providers ---

/// Singleton provider for the adapter datasource.
///
/// Uses [BluetoothBleDatasourceImpl] for a physical BLE ELM327 adapter
/// (Vgate iCar Pro BLE 4.0 or compatible) by default. When
/// [AppConfig.useTcpAdapter] is true (non-release builds only), uses
/// [TcpElm327DatasourceImpl] to reach a SimHub simulator or Wi-Fi adapter.
///
/// Select the source at build time:
///   flutter run --dart-define=ADAPTER_SOURCE=ble   (default, real hardware)
///   flutter run --dart-define=ADAPTER_SOURCE=tcp --dart-define=TCP_ADAPTER_ENDPOINT=10.0.2.2:35000
///
/// The web build cannot use BLE-over-TCP sockets, so it always uses
/// [WebSocketElm327DatasourceImpl]: the SimHub simulators the hosting
/// deployment lists in `/simulators.json`.
final bluetoothDatasourceProvider = Provider<BluetoothDatasource>((ref) {
  if (kIsWeb) {
    final datasource = WebSocketElm327DatasourceImpl(baseUri: Uri.base);
    ref.onDispose(() => datasource.dispose());
    return datasource;
  }
  if (AppConfig.useTcpAdapter) {
    final datasource = TcpElm327DatasourceImpl(
      endpoint: AppConfig.tcpAdapterEndpoint,
    );
    ref.onDispose(() => datasource.dispose());
    return datasource;
  }
  final datasource = BluetoothBleDatasourceImpl();
  ref.onDispose(() => datasource.dispose());
  return datasource;
});

/// Singleton provider for the Bluetooth repository implementation.
final bluetoothRepositoryProvider = Provider<BluetoothRepository>((ref) {
  final datasource = ref.watch(bluetoothDatasourceProvider);
  final repository = BluetoothRepositoryImpl(datasource);
  ref.onDispose(() => repository.dispose());
  return repository;
});

// --- Use Case Providers ---

/// Provider for the DiscoverDevices use case.
final discoverDevicesUseCaseProvider = Provider<DiscoverDevices>((ref) {
  return DiscoverDevices(ref.watch(bluetoothRepositoryProvider));
});

/// Provider for the ConnectObd use case.
final connectObdUseCaseProvider = Provider<ConnectObd>((ref) {
  return ConnectObd(ref.watch(bluetoothRepositoryProvider));
});

/// Provider for the DisconnectObd use case.
final disconnectObdUseCaseProvider = Provider<DisconnectObd>((ref) {
  return DisconnectObd(ref.watch(bluetoothRepositoryProvider));
});

// --- State Providers ---

/// Stream provider for connection state changes.
/// Listens to the repository's state machine transitions.
final connectionStateStreamProvider = StreamProvider<BtConnectionState>((ref) {
  final repository = ref.watch(bluetoothRepositoryProvider);
  return repository.connectionState;
});

/// Provider for the list of discovered Bluetooth devices.
/// Updated by the connection notifier during scanning.
final discoveredDevicesProvider =
    StateProvider<List<({String name, String address})>>((ref) => []);

/// Provider tracking the currently connected device info (name + address).
/// Set when a connection is established, cleared on disconnect.
final connectedDeviceProvider = StateProvider<({String name, String address})?>(
  (_) => null,
);

/// Provider for error messages to display to the user.
final connectionErrorProvider = StateProvider<String?>((ref) => null);

// --- Connection Controller ---

/// Notifier that orchestrates Bluetooth connection operations.
/// This is the main entry point for UI interactions.
final connectionControllerProvider =
    StateNotifierProvider<ConnectionController, BtConnectionState>((ref) {
      return ConnectionController(ref);
    });

/// Controller that manages Bluetooth connection state and operations.
///
/// Provides methods for:
/// - Scanning for devices (A.3)
/// - Connecting to a device (A.4, A.5)
/// - Disconnecting (A.7)
///
/// Auto-reconnect (A.6) is handled internally by BluetoothRepositoryImpl.
class ConnectionController extends StateNotifier<BtConnectionState> {
  final Ref _ref;

  ConnectionController(this._ref) : super(BtConnectionState.disconnected) {
    // Listen to repository state changes and sync our state
    _ref.listen(connectionStateStreamProvider, (previous, next) {
      next.whenData((connectionState) {
        state = connectionState;
      });
    });
  }

  /// Scan for available ELM327 Bluetooth devices.
  ///
  /// Updates [discoveredDevicesProvider] with found devices.
  /// Verifies: FR-101
  Future<void> scanForDevices() async {
    _ref.read(connectionErrorProvider.notifier).state = null;
    _ref.read(discoveredDevicesProvider.notifier).state = [];

    final discoverDevices = _ref.read(discoverDevicesUseCaseProvider);
    final result = await discoverDevices();

    result.fold(
      (failure) {
        _ref.read(connectionErrorProvider.notifier).state = failure.when(
          bluetooth: (message) => message,
          obd: (message, _) => message,
          database: (message) => message,
          network: (message, _) => message,
          unexpected: (message) => message,
        );
      },
      (devices) {
        _ref.read(discoveredDevicesProvider.notifier).state = devices;
      },
    );
  }

  /// Connect to a device at the given [address].
  ///
  /// Establishes SPP connection and runs ELM327 initialization.
  /// Also sets [connectedDeviceProvider] and auto-selects the vehicle profile.
  /// Verifies: FR-102
  Future<void> connectToDevice(String address) async {
    _ref.read(connectionErrorProvider.notifier).state = null;

    final connectObd = _ref.read(connectObdUseCaseProvider);
    final result = await connectObd(address);

    result.fold(
      (failure) {
        _ref.read(connectionErrorProvider.notifier).state = failure.when(
          bluetooth: (message) => message,
          obd: (message, _) => message,
          database: (message) => message,
          network: (message, _) => message,
          unexpected: (message) => message,
        );
      },
      (_) {
        // Success — state is updated via the stream listener.
        // connectedDeviceProvider + selectedProfileFilenameProvider are
        // already set by the connection_screen's profile picker dialog.
      },
    );
  }

  /// Disconnect from the current device.
  ///
  /// Verifies: FR-105
  Future<void> disconnect() async {
    _ref.read(connectionErrorProvider.notifier).state = null;

    final disconnectObd = _ref.read(disconnectObdUseCaseProvider);
    final result = await disconnectObd();

    result.fold(
      (failure) {
        _ref.read(connectionErrorProvider.notifier).state = failure.when(
          bluetooth: (message) => message,
          obd: (message, _) => message,
          database: (message) => message,
          network: (message, _) => message,
          unexpected: (message) => message,
        );
      },
      (_) {
        // Success — state is updated via the stream listener
      },
    );
  }
}
