import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../repositories/bluetooth_repository.dart';

/// Use case: Disconnect from ELM327 OBD adapter.
///
/// Verifies: FR-105 (manual disconnect)
class DisconnectObd {
  final BluetoothRepository _bluetoothRepository;

  DisconnectObd(this._bluetoothRepository);

  /// Execute the disconnect use case.
  ///
  /// Cleanly disconnects from the current ELM327 device,
  /// resets state machine to disconnected.
  ///
  /// Returns [Right(void)] on success or [Left(Failure)] on error.
  Future<Either<Failure, void>> call() {
    return _bluetoothRepository.disconnect();
  }
}
