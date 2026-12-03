import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../repositories/bluetooth_repository.dart';

/// Use case: Connect to ELM327 OBD adapter via Bluetooth.
///
/// Verifies: FR-101, FR-102
/// Implements the connection + initialization flow described in plan.md §4.2.
///
/// The heavy lifting (SPP connection + ELM327 init sequence) is handled by
/// [BluetoothRepository.connect], which transitions through the state machine:
/// Connecting → Initializing → Connected
class ConnectObd {
  final BluetoothRepository _bluetoothRepository;

  ConnectObd(this._bluetoothRepository);

  /// Execute the connection use case.
  ///
  /// 1. Connect to the device at [deviceAddress] via SPP
  /// 2. Run ELM327 initialization sequence (ATZ, ATE0, ATL0, ATS0, ATSP0)
  /// 3. Verify each response
  /// 4. Transition state machine to Connected
  ///
  /// Returns [Right(void)] on success or [Left(Failure)] on error.
  Future<Either<Failure, void>> call(String deviceAddress) {
    return _bluetoothRepository.connect(deviceAddress);
  }
}
