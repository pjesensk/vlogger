/// Concrete telemetry repository — orchestrates PID queries, polling, and local storage.
///
/// Implements: FR-301 (query real-time vehicle data)
/// Implements: FR-310 (configurable logging frequency 1-10 Hz)
/// Implements: FR-401 (cache all telemetry data locally)
/// Implements: FR-402 (store in SQLite via Drift)
/// Implements: FR-403 (offline operation)
/// Implements: NFR-01 (telemetry logging latency < 100ms per PID)
library;

import 'dart:async';

import 'package:drift/drift.dart';
import 'package:fpdart/fpdart.dart';

import '../../core/errors/failures.dart';
import '../../core/utils/pid_parser.dart';
import '../../domain/entities/logging_session.dart';
import '../../domain/entities/telemetry_reading.dart' as entity;
import '../../domain/entities/vehicle_profile.dart';
import '../../domain/repositories/bluetooth_repository.dart';
import '../../domain/repositories/telemetry_repository.dart';
import '../datasources/local_db/app_database.dart';

/// Implementation of [TelemetryRepository] using BT for OBD queries and Drift for storage.
class TelemetryRepositoryImpl implements TelemetryRepository {
  final BluetoothRepository _btRepository;
  final AppDatabase _database;
  final PidParser _pidParser;

  /// Controller for the live telemetry stream.
  final StreamController<PidReading> _telemetryController =
      StreamController<PidReading>.broadcast();

  /// Timer for the polling loop.
  Timer? _pollingTimer;

  /// Whether the polling loop is active.
  bool _isPolling = false;

  /// Buffer for batch writes (accumulated per second).
  final List<TelemetryReadingsCompanion> _writeBuffer = [];

  /// Timer for flushing the write buffer.
  Timer? _flushTimer;

  TelemetryRepositoryImpl({
    required BluetoothRepository btRepository,
    required AppDatabase database,
    PidParser? pidParser,
  }) : _btRepository = btRepository,
       _database = database,
       _pidParser = pidParser ?? PidParser();

  // ==========================================================================
  // PID Query Operations
  // ==========================================================================

  @override
  Future<Either<Failure, PidReading>> queryPid(PidDefinition pid) async {
    try {
      // Send Mode 01 + PID code command
      final command = '01${pid.pid}';
      final response = await _btRepository.sendCommand(command);

      final Either<Failure, PidReading> result = response.fold(
        (failure) => Left(failure),
        (rawResponse) {
          final reading = _pidParser.parse(rawResponse, pid);
          if (reading == null) {
            return Left(
              Failure.obd(
                message: 'Failed to parse PID ${pid.pid} response',
                rawResponse: rawResponse,
              ),
            );
          }
          return Right(reading);
        },
      );
      return result;
    } catch (e) {
      return Left(Failure.obd(message: 'PID query error: $e'));
    }
  }

  @override
  Future<Either<Failure, List<PidReading>>> queryAllPids(
    VehicleProfile profile,
  ) async {
    final readings = <PidReading>[];

    for (final pid in profile.standardPids) {
      final result = await queryPid(pid);
      result.fold(
        (_) {}, // Skip failed PIDs
        (reading) => readings.add(reading),
      );
    }

    if (readings.isEmpty) {
      return const Left(Failure.obd(message: 'No PIDs returned valid data'));
    }

    return Right(readings);
  }

  @override
  Future<Either<Failure, Set<String>>> discoverSupportedPids() async {
    try {
      final supportedPids = <String>{};

      // Query PID 00 (PIDs 01-20 supported)
      final response00 = await _btRepository.sendCommand('0100');
      response00.fold(
        (_) {},
        (raw) => supportedPids.addAll(_pidParser.parseSupportedPids(raw, '00')),
      );

      // If PID 20 is supported, query next range
      if (supportedPids.contains('20')) {
        final response20 = await _btRepository.sendCommand('0120');
        response20.fold(
          (_) {},
          (raw) =>
              supportedPids.addAll(_pidParser.parseSupportedPids(raw, '20')),
        );
      }

      // If PID 40 is supported, query next range
      if (supportedPids.contains('40')) {
        final response40 = await _btRepository.sendCommand('0140');
        response40.fold(
          (_) {},
          (raw) =>
              supportedPids.addAll(_pidParser.parseSupportedPids(raw, '40')),
        );
      }

      return Right(supportedPids);
    } catch (e) {
      return Left(Failure.obd(message: 'PID discovery error: $e'));
    }
  }

  // ==========================================================================
  // Logging Session Operations
  // ==========================================================================

  @override
  Future<Either<Failure, LoggingSession>> startSession({
    required VehicleProfile profile,
    required int frequencyHz,
    required List<PidDefinition> pidsToLog,
  }) async {
    try {
      final pidCodes = pidsToLog.map((p) => p.pid).join(',');
      final now = DateTime.now();

      final sessionId = await _database.createSession(
        SessionsCompanion.insert(
          vehicleName: profile.name,
          startTime: now,
          frequencyHz: Value(frequencyHz),
          pidCodes: pidCodes,
        ),
      );

      final session = LoggingSession(
        id: sessionId,
        vehicleName: profile.name,
        startTime: now,
        frequencyHz: frequencyHz,
        pidCodes: pidCodes,
      );

      // Start polling and buffer flushing
      startPolling(
        pids: pidsToLog,
        frequencyHz: frequencyHz,
        sessionId: sessionId,
      );

      return Right(session);
    } catch (e) {
      return Left(Failure.database(message: 'Failed to start session: $e'));
    }
  }

  @override
  Future<Either<Failure, LoggingSession>> stopSession(int sessionId) async {
    try {
      stopPolling();
      await _flushWriteBuffer();

      final now = DateTime.now();
      final readingCount = await _database.getReadingCount(sessionId);

      await _database.updateSession(
        SessionsCompanion(
          id: Value(sessionId),
          endTime: Value(now),
          status: const Value('stopped'),
          readingCount: Value(readingCount),
        ),
      );

      final dbSession = await _database.getSession(sessionId);
      if (dbSession == null) {
        return const Left(Failure.database(message: 'Session not found'));
      }

      return Right(
        LoggingSession(
          id: dbSession.id,
          vehicleName: dbSession.vehicleName,
          startTime: dbSession.startTime,
          endTime: dbSession.endTime,
          status: SessionStatus.stopped,
          frequencyHz: dbSession.frequencyHz,
          readingCount: dbSession.readingCount,
          pidCodes: dbSession.pidCodes,
        ),
      );
    } catch (e) {
      return Left(Failure.database(message: 'Failed to stop session: $e'));
    }
  }

  @override
  Future<LoggingSession?> getActiveSession() async {
    final sessions = await _database.getAllSessions();
    final active = sessions.where((s) => s.status == 'active').firstOrNull;
    if (active == null) return null;

    return LoggingSession(
      id: active.id,
      vehicleName: active.vehicleName,
      startTime: active.startTime,
      endTime: active.endTime,
      status: SessionStatus.active,
      frequencyHz: active.frequencyHz,
      readingCount: active.readingCount,
      pidCodes: active.pidCodes,
    );
  }

  // ==========================================================================
  // Data Storage Operations
  // ==========================================================================

  @override
  Future<Either<Failure, void>> storeReadings(
    List<entity.TelemetryReading> readings,
  ) async {
    try {
      final companions = readings
          .map(
            (r) => TelemetryReadingsCompanion.insert(
              sessionId: r.sessionId,
              pidCode: r.pidCode,
              pidName: r.pidName,
              value: r.value,
              unit: r.unit,
              timestamp: r.timestamp,
              rawHex: Value(r.rawHex),
            ),
          )
          .toList();

      await _database.insertReadingsBatch(companions);
      return const Right(null);
    } catch (e) {
      return Left(Failure.database(message: 'Failed to store readings: $e'));
    }
  }

  @override
  Future<Either<Failure, List<entity.TelemetryReading>>> getSessionReadings(
    int sessionId, {
    String? pidCode,
    int? limit,
  }) async {
    try {
      final dbReadings = await _database.getReadings(
        sessionId,
        pidCode: pidCode,
        limit: limit,
      );

      final readings = dbReadings
          .map(
            (r) => entity.TelemetryReading(
              id: r.id,
              sessionId: r.sessionId,
              pidCode: r.pidCode,
              pidName: r.pidName,
              value: r.value,
              unit: r.unit,
              timestamp: r.timestamp,
              rawHex: r.rawHex,
            ),
          )
          .toList();

      return Right(readings);
    } catch (e) {
      return Left(Failure.database(message: 'Failed to get readings: $e'));
    }
  }

  // ==========================================================================
  // Historical Session Operations
  // ==========================================================================

  @override
  Future<Either<Failure, List<LoggingSession>>> getAllSessions() async {
    try {
      final dbSessions = await _database.getAllSessions();
      final sessions = dbSessions
          .map(
            (s) => LoggingSession(
              id: s.id,
              vehicleName: s.vehicleName,
              startTime: s.startTime,
              endTime: s.endTime,
              status: _parseStatus(s.status),
              frequencyHz: s.frequencyHz,
              readingCount: s.readingCount,
              pidCodes: s.pidCodes,
            ),
          )
          .toList();
      return Right(sessions);
    } catch (e) {
      return Left(Failure.database(message: 'Failed to get sessions: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> deleteSession(int sessionId) async {
    try {
      await _database.deleteSession(sessionId);
      return const Right(null);
    } catch (e) {
      return Left(Failure.database(message: 'Failed to delete session: $e'));
    }
  }

  // ==========================================================================
  // Polling Loop (FR-310: configurable 1-10 Hz)
  // ==========================================================================

  @override
  void startPolling({
    required List<PidDefinition> pids,
    required int frequencyHz,
    required int sessionId,
  }) {
    if (_isPolling) stopPolling();

    _isPolling = true;
    final intervalMs = (1000 / frequencyHz).round();

    // Start buffer flush timer (flush every second for batch writes)
    _flushTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _flushWriteBuffer();
    });

    // Start polling timer
    _pollingTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) => _pollCycle(pids, sessionId),
    );
  }

  @override
  void stopPolling() {
    _isPolling = false;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _flushTimer?.cancel();
    _flushTimer = null;
  }

  @override
  bool get isPolling => _isPolling;

  @override
  Stream<PidReading> get telemetryStream => _telemetryController.stream;

  // ==========================================================================
  // Private Helpers
  // ==========================================================================

  /// Guard to prevent overlapping poll cycles.
  bool _cycleInProgress = false;

  /// Execute one polling cycle: query all PIDs sequentially.
  /// If the previous cycle hasn't finished yet, this tick is skipped.
  Future<void> _pollCycle(List<PidDefinition> pids, int sessionId) async {
    if (!_isPolling) return;
    if (_cycleInProgress) return; // Skip — previous cycle still running
    _cycleInProgress = true;

    for (final pid in pids) {
      if (!_isPolling) return; // Check if stopped mid-cycle

      final result = await queryPid(pid);
      result.fold(
        (_) {}, // Skip failed PIDs silently during polling
        (reading) {
          // Emit to live stream
          _telemetryController.add(reading);

          // Buffer for batch DB write
          _writeBuffer.add(
            TelemetryReadingsCompanion.insert(
              sessionId: sessionId,
              pidCode: reading.pid.pid,
              pidName: reading.pid.name,
              value: reading.value,
              unit: reading.pid.unit,
              timestamp: reading.timestamp,
              rawHex: Value(
                reading.rawBytes
                    .map((b) => b.toRadixString(16).padLeft(2, '0'))
                    .join(),
              ),
            ),
          );
        },
      );
    }
    _cycleInProgress = false;
  }

  @override
  Future<void> flushBuffer() => _flushWriteBuffer();

  /// Flush the write buffer to the database.
  Future<void> _flushWriteBuffer() async {
    if (_writeBuffer.isEmpty) return;

    final toWrite = List<TelemetryReadingsCompanion>.from(_writeBuffer);
    _writeBuffer.clear();

    try {
      await _database.insertReadingsBatch(toWrite);
    } catch (e) {
      // On failure, re-add to buffer for next attempt
      print('[Telemetry] DB write of ${toWrite.length} readings failed: $e');
      _writeBuffer.insertAll(0, toWrite);
    }
  }

  /// Parse session status string from database.
  SessionStatus _parseStatus(String status) {
    switch (status) {
      case 'active':
        return SessionStatus.active;
      case 'stopped':
        return SessionStatus.stopped;
      case 'interrupted':
        return SessionStatus.interrupted;
      case 'uploaded':
        return SessionStatus.uploaded;
      default:
        return SessionStatus.stopped;
    }
  }

  /// Dispose resources.
  void dispose() {
    stopPolling();
    _telemetryController.close();
  }
}
