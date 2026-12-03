/// Abstract telemetry repository — defines the contract for telemetry operations.
///
/// Implements: FR-301 (query real-time vehicle data via Mode 01)
/// Implements: FR-310 (configurable logging frequency)
/// Implements: FR-401 (cache all telemetry data locally)
library;

import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../../core/utils/pid_parser.dart';
import '../entities/logging_session.dart';
import '../entities/telemetry_reading.dart';
import '../entities/vehicle_profile.dart';

/// Contract for telemetry data operations: querying, logging, and storage.
abstract class TelemetryRepository {
  // ==========================================================================
  // PID Query Operations (FR-301)
  // ==========================================================================

  /// Query a single PID from the vehicle and return the parsed reading.
  Future<Either<Failure, PidReading>> queryPid(PidDefinition pid);

  /// Query all standard PIDs for the given vehicle profile.
  Future<Either<Failure, List<PidReading>>> queryAllPids(
      VehicleProfile profile);

  /// Discover which PIDs are supported by the connected vehicle.
  /// Returns a set of hex PID codes (e.g. {"0C", "0D", "05"}).
  Future<Either<Failure, Set<String>>> discoverSupportedPids();

  // ==========================================================================
  // Logging Session Operations (FR-401, FR-403)
  // ==========================================================================

  /// Start a new logging session with the given parameters.
  Future<Either<Failure, LoggingSession>> startSession({
    required VehicleProfile profile,
    required int frequencyHz,
    required List<PidDefinition> pidsToLog,
  });

  /// Stop the currently active logging session.
  Future<Either<Failure, LoggingSession>> stopSession(int sessionId);

  /// Get the currently active session, if any.
  Future<LoggingSession?> getActiveSession();

  // ==========================================================================
  // Data Storage Operations (FR-401, FR-402)
  // ==========================================================================

  /// Store a batch of telemetry readings to local database.
  Future<Either<Failure, void>> storeReadings(
      List<TelemetryReading> readings);

  /// Flush any buffered readings to the database.
  /// Call before reading session data to ensure all data is persisted.
  Future<void> flushBuffer();

  /// Get readings for a session, optionally filtered.
  Future<Either<Failure, List<TelemetryReading>>> getSessionReadings(
    int sessionId, {
    String? pidCode,
    int? limit,
  });

  // ==========================================================================
  // Historical Session Operations (FR-404)
  // ==========================================================================

  /// Get all historical logging sessions.
  Future<Either<Failure, List<LoggingSession>>> getAllSessions();

  /// Delete a session and all its readings.
  Future<Either<Failure, void>> deleteSession(int sessionId);

  // ==========================================================================
  // Polling Loop Control (FR-310)
  // ==========================================================================

  /// Start the continuous polling loop at the given frequency.
  ///
  /// Emits readings via [telemetryStream].
  void startPolling({
    required List<PidDefinition> pids,
    required int frequencyHz,
    required int sessionId,
  });

  /// Stop the continuous polling loop.
  void stopPolling();

  /// Whether the polling loop is currently active.
  bool get isPolling;

  /// Stream of live telemetry readings from the polling loop.
  Stream<PidReading> get telemetryStream;
}
