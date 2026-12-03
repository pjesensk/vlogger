import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../data/datasources/bluetooth_datasource.dart';
import '../../data/datasources/bluetooth_ble_datasource_impl.dart';
import '../../data/datasources/simulator_elm327_datasource.dart';
import '../../data/repositories/bluetooth_repository_impl.dart';
import '../../domain/entities/connection_state.dart';
import '../../domain/repositories/bluetooth_repository.dart';
import '../../domain/usecases/connect_obd.dart';
import '../../domain/usecases/disconnect_obd.dart';
import '../../domain/usecases/discover_devices.dart';
import 'telemetry_providers.dart';

// --- Data Layer Providers ---

/// Singleton provider for the Bluetooth datasource.
///
/// When [AppConfig.simulatorMode] is true, uses [SimulatorElm327Datasource]
/// which generates realistic ELM327 responses without hardware.
/// When false, uses [BluetoothBleDatasourceImpl] for real BLE hardware
/// (Vgate iCar Pro BLE 4.0 or compatible ELM327 BLE adapters).
///
/// Switch modes via:
///   flutter run --dart-define=SIMULATOR_MODE=true   (simulator)
///   flutter run --dart-define=SIMULATOR_MODE=false  (real hardware)
final bluetoothDatasourceProvider = Provider<BluetoothDatasource>((ref) {
  if (AppConfig.simulatorMode) {
    final datasource = SimulatorElm327Datasource();
    ref.onDispose(() => datasource.dispose());
    return datasource;
  } else {
    final datasource = BluetoothBleDatasourceImpl();
    ref.onDispose(() => datasource.dispose());
    return datasource;
  }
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
final connectionStateStreamProvider =
    StreamProvider<BtConnectionState>((ref) {
  final repository = ref.watch(bluetoothRepositoryProvider);
  return repository.connectionState;
});

/// Provider for the list of discovered Bluetooth devices.
/// Updated by the connection notifier during scanning.
final discoveredDevicesProvider =
    StateProvider<List<({String name, String address})>>((ref) => []);

/// Provider tracking the currently connected device info (name + address).
/// Set when a connection is established, cleared on disconnect.
final connectedDeviceProvider =
    StateProvider<({String name, String address})?>((_) => null);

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

    // In simulator mode, pass the selected vehicle profile to the simulator
    // so it generates appropriate telemetry data for the chosen vehicle.
    if (AppConfig.simulatorMode) {
      final profile = _ref.read(selectedProfileFilenameProvider);
      final datasource =
          _ref.read(bluetoothDatasourceProvider) as SimulatorElm327Datasource;
      datasource.selectedProfile = profile;
    }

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
