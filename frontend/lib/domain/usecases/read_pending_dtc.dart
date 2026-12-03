import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../entities/dtc.dart';
import '../repositories/obd_repository.dart';

/// Use case: Read pending Diagnostic Trouble Codes from vehicle ECU.
///
/// Sends OBD-II Mode 07 command via the OBD repository.
/// Pending DTCs are codes that have been detected but not yet confirmed
/// (i.e., the fault has occurred but hasn't persisted long enough to be stored).
///
/// Verifies: FR-202
class ReadPendingDtc {
  final ObdRepository _obdRepository;

  ReadPendingDtc(this._obdRepository);

  /// Execute the read pending DTCs use case.
  ///
  /// Returns [Right(List<Dtc>)] on success (may be empty),
  /// or [Left(Failure)] on communication error.
  Future<Either<Failure, List<Dtc>>> call() {
    return _obdRepository.readPendingDtcs();
  }
}
