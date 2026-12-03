import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../entities/dtc.dart';
import '../repositories/obd_repository.dart';

/// Use case: Read stored Diagnostic Trouble Codes from vehicle ECU.
///
/// Sends OBD-II Mode 03 command via the OBD repository.
/// Returns a list of confirmed/stored DTCs with descriptions.
///
/// Verifies: FR-201, FR-203, FR-204
class ReadDtc {
  final ObdRepository _obdRepository;

  ReadDtc(this._obdRepository);

  /// Execute the read DTCs use case.
  ///
  /// Returns [Right(List<Dtc>)] on success (may be empty if no DTCs stored),
  /// or [Left(Failure)] on communication error.
  Future<Either<Failure, List<Dtc>>> call() {
    return _obdRepository.readStoredDtcs();
  }
}
