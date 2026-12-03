/// Drift (SQLite) database definition for VLogger local storage.
///
/// Implements: FR-402 (store data in structured format — SQLite)
/// Implements: FR-401 (cache all telemetry data locally)
/// Implements: FR-403 (support offline operation)
/// Implements: NFR-05 (local cache supports minimum 100 hours of logging)
library;

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'app_database.g.dart';

// ============================================================================
// Table Definitions
// ============================================================================

/// Sessions table — tracks logging session metadata.
class Sessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get vehicleName => text()();
  DateTimeColumn get startTime => dateTime()();
  DateTimeColumn get endTime => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get frequencyHz => integer().withDefault(const Constant(5))();
  IntColumn get readingCount => integer().withDefault(const Constant(0))();
  TextColumn get pidCodes => text()();
  TextColumn get notes => text().nullable()();
}

/// Telemetry readings table — stores individual data points.
///
/// Indexed on sessionId + timestamp for efficient range queries.
class TelemetryReadings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId => integer().references(Sessions, #id)();
  TextColumn get pidCode => text()();
  TextColumn get pidName => text()();
  RealColumn get value => real()();
  TextColumn get unit => text()();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get rawHex => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [];

  @override
  List<String> get customConstraints => [];
}

/// DTC events table — stores diagnostic trouble code history.
class DtcEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get dtcCode => text()();
  TextColumn get description => text()();
  TextColumn get category => text()();
  TextColumn get eventType => text()(); // 'read' or 'cleared'
  DateTimeColumn get timestamp => dateTime()();
  IntColumn get sessionId => integer().nullable()();
}

// ============================================================================
// Database Class
// ============================================================================

@DriftDatabase(tables: [Sessions, TelemetryReadings, DtcEvents])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// For testing — accepts a custom query executor.
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          // Create index for fast telemetry queries by session and time
          await customStatement(
            'CREATE INDEX idx_readings_session_time ON telemetry_readings(session_id, timestamp)',
          );
          // Create index for fast PID filtering
          await customStatement(
            'CREATE INDEX idx_readings_pid ON telemetry_readings(session_id, pid_code)',
          );
        },
      );

  // ==========================================================================
  // Session Operations
  // ==========================================================================

  /// Create a new logging session, returns the inserted row ID.
  Future<int> createSession(SessionsCompanion session) async {
    return into(sessions).insert(session);
  }

  /// Update a session (e.g., set end time, update status/reading count).
  Future<bool> updateSession(SessionsCompanion session) async {
    return (update(sessions)
          ..where((s) => s.id.equals(session.id.value)))
        .write(session)
        .then((rows) => rows > 0);
  }

  /// Get all sessions, most recent first.
  Future<List<Session>> getAllSessions() {
    return (select(sessions)..orderBy([(s) => OrderingTerm.desc(s.startTime)]))
        .get();
  }

  /// Get a session by ID.
  Future<Session?> getSession(int id) {
    return (select(sessions)..where((s) => s.id.equals(id)))
        .getSingleOrNull();
  }

  /// Delete a session and all its readings.
  Future<void> deleteSession(int sessionId) async {
    await (delete(telemetryReadings)
          ..where((r) => r.sessionId.equals(sessionId)))
        .go();
    await (delete(sessions)..where((s) => s.id.equals(sessionId))).go();
  }

  // ==========================================================================
  // Telemetry Reading Operations
  // ==========================================================================

  /// Insert a batch of telemetry readings (optimized for high-frequency logging).
  Future<void> insertReadingsBatch(
      List<TelemetryReadingsCompanion> readings) async {
    await batch((b) {
      b.insertAll(telemetryReadings, readings);
    });
  }

  /// Insert a single telemetry reading.
  Future<int> insertReading(TelemetryReadingsCompanion reading) {
    return into(telemetryReadings).insert(reading);
  }

  /// Get readings for a session, optionally filtered by PID code.
  Future<List<TelemetryReading>> getReadings(
    int sessionId, {
    String? pidCode,
    DateTime? startTime,
    DateTime? endTime,
    int? limit,
  }) {
    final query = select(telemetryReadings)
      ..where((r) => r.sessionId.equals(sessionId));

    if (pidCode != null) {
      query.where((r) => r.pidCode.equals(pidCode));
    }
    if (startTime != null) {
      query.where((r) => r.timestamp.isBiggerOrEqualValue(startTime));
    }
    if (endTime != null) {
      query.where((r) => r.timestamp.isSmallerOrEqualValue(endTime));
    }

    query.orderBy([(r) => OrderingTerm.asc(r.timestamp)]);

    if (limit != null) {
      query.limit(limit);
    }

    return query.get();
  }

  /// Get the count of readings for a session.
  Future<int> getReadingCount(int sessionId) async {
    final count = telemetryReadings.id.count();
    final query = selectOnly(telemetryReadings)
      ..addColumns([count])
      ..where(telemetryReadings.sessionId.equals(sessionId));
    final result = await query.getSingle();
    return result.read(count) ?? 0;
  }

  // ==========================================================================
  // DTC Event Operations
  // ==========================================================================

  /// Insert a DTC event.
  Future<int> insertDtcEvent(DtcEventsCompanion event) {
    return into(dtcEvents).insert(event);
  }

  /// Get all DTC events, most recent first.
  Future<List<DtcEvent>> getDtcHistory({int? limit}) {
    final query = select(dtcEvents)
      ..orderBy([(e) => OrderingTerm.desc(e.timestamp)]);
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }

  // ==========================================================================
  // Storage Management (FR-405)
  // ==========================================================================

  /// Get total database size estimate (number of telemetry readings).
  Future<int> getTotalReadingCount() async {
    final count = telemetryReadings.id.count();
    final query = selectOnly(telemetryReadings)..addColumns([count]);
    final result = await query.getSingle();
    return result.read(count) ?? 0;
  }

  /// Delete sessions older than the given date (for storage management).
  Future<int> deleteSessionsOlderThan(DateTime cutoff) async {
    // First get session IDs to delete
    final oldSessions = await (select(sessions)
          ..where((s) => s.startTime.isSmallerThanValue(cutoff)))
        .get();

    int deleted = 0;
    for (final session in oldSessions) {
      await deleteSession(session.id);
      deleted++;
    }
    return deleted;
  }
}

// ============================================================================
// Database Connection Factory
// ============================================================================

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'vlogger.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
