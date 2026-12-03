import 'package:fpdart/fpdart.dart';

import '../../core/constants/obd_pids.dart';
import '../../core/errors/failures.dart';
import '../../core/utils/dtc_parser.dart';
import '../../core/utils/elm327_parser.dart';
import '../../domain/entities/dtc.dart';
import '../../domain/repositories/bluetooth_repository.dart';
import '../../domain/repositories/obd_repository.dart';

/// Concrete implementation of [ObdRepository].
///
/// Sends OBD-II commands through the [BluetoothRepository] and parses
/// the ELM327 responses using [DtcParser].
///
/// This class depends on an active Bluetooth connection being established
/// (Phase A). All commands go through [BluetoothRepository.sendCommand].
///
/// Verifies: FR-201, FR-202, FR-205
class ObdRepositoryImpl implements ObdRepository {
  final BluetoothRepository _bluetoothRepository;

  ObdRepositoryImpl(this._bluetoothRepository);

  @override
  Future<Either<Failure, List<Dtc>>> readStoredDtcs() async {
    if (!_bluetoothRepository.isConnected) {
      return const Left(
        Failure.bluetooth(message: 'Not connected to OBD adapter'),
      );
    }

    // Send Mode 03 command to read stored DTCs
    final result = await _bluetoothRepository.sendCommand(ObdModes.readDtc);

    return result.fold(
      (failure) => Left(failure),
      (response) {
        // Check for communication errors
        if (Elm327Parser.isError(response)) {
          return Left(Failure.obd(
            message: 'Failed to read DTCs: adapter error',
            rawResponse: response,
          ));
        }

        // Parse the DTC response
        final dtcs = DtcParser.parseStoredDtcs(response);
        return Right(dtcs);
      },
    );
  }

  @override
  Future<Either<Failure, List<Dtc>>> readPendingDtcs() async {
    if (!_bluetoothRepository.isConnected) {
      return const Left(
        Failure.bluetooth(message: 'Not connected to OBD adapter'),
      );
    }

    // Send Mode 07 command to read pending DTCs
    final result = await _bluetoothRepository.sendCommand(ObdModes.pendingDtc);

    return result.fold(
      (failure) => Left(failure),
      (response) {
        // Check for communication errors
        if (Elm327Parser.isError(response)) {
          return Left(Failure.obd(
            message: 'Failed to read pending DTCs: adapter error',
            rawResponse: response,
          ));
        }

        // Parse the DTC response
        final dtcs = DtcParser.parsePendingDtcs(response);
        return Right(dtcs);
      },
    );
  }

  @override
  Future<Either<Failure, void>> clearDtcs() async {
    if (!_bluetoothRepository.isConnected) {
      return const Left(
        Failure.bluetooth(message: 'Not connected to OBD adapter'),
      );
    }

    // Send Mode 04 command to clear DTCs
    final result = await _bluetoothRepository.sendCommand(ObdModes.clearDtc);

    return result.fold(
      (failure) => Left(failure),
      (response) {
        // Check for communication errors
        if (Elm327Parser.isError(response)) {
          return Left(Failure.obd(
            message: 'Failed to clear DTCs: adapter error',
            rawResponse: response,
          ));
        }

        // Verify the ECU confirmed the clear
        if (!DtcParser.isClearSuccessful(response)) {
          return Left(Failure.obd(
            message: 'ECU did not confirm DTC clear',
            rawResponse: response,
          ));
        }

        return const Right(null);
      },
    );
  }
}
