import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../entities/connection_state.dart';

/// Abstract repository interface for Bluetooth operations.
///
/// Implementations live in data/repositories/.
/// This separation allows mocking for tests and swapping BT implementations.
abstract class BluetoothRepository {
  /// Stream of connection state changes.
  Stream<BtConnectionState> get connectionState;

  /// Discover available Bluetooth devices (filtered for ELM327).
  /// Returns list of (name, address) tuples.
  Future<Either<Failure, List<({String name, String address})>>>
  discoverDevices();

  /// Connect to a specific device by address via SPP.
  Future<Either<Failure, void>> connect(String address);

  /// Disconnect from the current device.
  Future<Either<Failure, void>> disconnect();

  /// Send a raw command string to the connected device.
  /// Returns the raw response string.
  Future<Either<Failure, String>> sendCommand(String command);

  /// Whether a device is currently connected.
  bool get isConnected;
}
