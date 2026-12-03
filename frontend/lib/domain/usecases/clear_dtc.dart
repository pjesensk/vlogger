import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../repositories/obd_repository.dart';

/// Use case: Clear all Diagnostic Trouble Codes from vehicle ECU.
///
/// Sends OBD-II Mode 04 command via the OBD repository.
///
/// ⚠️ SAFETY: This operation is irreversible and also resets
/// readiness monitors. The presentation layer MUST confirm with
/// the user before calling this use case (FR-206).
///
/// Verifies: FR-205
class ClearDtc {
  final ObdRepository _obdRepository;

  ClearDtc(this._obdRepository);

  /// Execute the clear DTCs use case.
  ///
  /// Returns [Right(void)] on success,
  /// or [Left(Failure)] on communication error.
  ///
  /// Note: Caller is responsible for user confirmation (FR-206).
  Future<Either<Failure, void>> call() {
    return _obdRepository.clearDtcs();
  }
}
