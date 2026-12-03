import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../repositories/bluetooth_repository.dart';

/// Use case: Discover Bluetooth devices (filtered for ELM327).
///
/// Verifies: FR-101 (discover and pair with Vgate iCar Pro BLE devices)
class DiscoverDevices {
  final BluetoothRepository _bluetoothRepository;

  DiscoverDevices(this._bluetoothRepository);

  /// Execute device discovery.
  ///
  /// Returns a list of discovered devices as (name, address) records,
  /// or a [Failure] if discovery fails.
  Future<Either<Failure, List<({String name, String address})>>> call() {
    return _bluetoothRepository.discoverDevices();
  }
}
