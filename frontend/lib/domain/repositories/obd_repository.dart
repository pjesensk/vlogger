import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../entities/dtc.dart';

/// Abstract repository interface for OBD-II diagnostic operations.
///
/// This interface abstracts the OBD-II protocol commands (Mode 03, 04, 07)
/// behind domain-level operations. Implementations handle the ELM327
/// command/response framing and parsing.
///
/// Verifies: FR-201, FR-202, FR-205
abstract class ObdRepository {
  /// Read all stored (confirmed) DTCs from the vehicle ECU.
  ///
  /// Sends OBD-II Mode 03 command and parses the response.
  /// Returns empty list if no DTCs are stored ("NO DATA" response).
  ///
  /// Verifies: FR-201
  Future<Either<Failure, List<Dtc>>> readStoredDtcs();

  /// Read all pending (not yet confirmed) DTCs from the vehicle ECU.
  ///
  /// Sends OBD-II Mode 07 command and parses the response.
  /// Returns empty list if no pending DTCs ("NO DATA" response).
  ///
  /// Verifies: FR-202
  Future<Either<Failure, List<Dtc>>> readPendingDtcs();

  /// Clear all DTCs and reset readiness monitors.
  ///
  /// Sends OBD-II Mode 04 command. This is irreversible —
  /// caller is responsible for confirming with the user first.
  ///
  /// Verifies: FR-205
  Future<Either<Failure, void>> clearDtcs();
}
