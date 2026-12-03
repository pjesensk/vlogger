/// Logging session entity — represents a telemetry recording session.
///
/// Implements: FR-401 (cache all telemetry data locally)
/// Implements: FR-403 (support offline operation)
/// Implements: FR-404 (allow browsing historical logged sessions)
library;

/// The current state of a logging session.
enum SessionStatus {
  /// Session is actively recording telemetry.
  active,

  /// Session was stopped normally by the user.
  stopped,

  /// Session was interrupted (BT disconnect, app crash, etc.).
  interrupted,

  /// Session data has been uploaded to backend.
  uploaded,
}

/// Represents a telemetry logging session.
class LoggingSession {
  /// Unique identifier (auto-increment from database).
  final int? id;

  /// Vehicle profile name used for this session.
  final String vehicleName;

  /// Session start time.
  final DateTime startTime;

  /// Session end time (null if still active).
  final DateTime? endTime;

  /// Current session status.
  final SessionStatus status;

  /// Logging frequency used (Hz).
  final int frequencyHz;

  /// Number of readings recorded in this session.
  final int readingCount;

  /// PIDs that were logged in this session (comma-separated codes).
  final String pidCodes;

  /// Optional notes/tags for the session.
  final String? notes;

  const LoggingSession({
    this.id,
    required this.vehicleName,
    required this.startTime,
    this.endTime,
    this.status = SessionStatus.active,
    required this.frequencyHz,
    this.readingCount = 0,
    required this.pidCodes,
    this.notes,
  });

  /// Duration of the session.
  Duration get duration {
    final end = endTime ?? DateTime.now();
    return end.difference(startTime);
  }

  /// Human-readable duration string.
  String get durationFormatted {
    final d = duration;
    if (d.inHours > 0) {
      return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
    } else if (d.inMinutes > 0) {
      return '${d.inMinutes}m ${d.inSeconds.remainder(60)}s';
    }
    return '${d.inSeconds}s';
  }

  /// Create a copy with updated fields.
  LoggingSession copyWith({
    int? id,
    String? vehicleName,
    DateTime? startTime,
    DateTime? endTime,
    SessionStatus? status,
    int? frequencyHz,
    int? readingCount,
    String? pidCodes,
    String? notes,
  }) {
    return LoggingSession(
      id: id ?? this.id,
      vehicleName: vehicleName ?? this.vehicleName,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      status: status ?? this.status,
      frequencyHz: frequencyHz ?? this.frequencyHz,
      readingCount: readingCount ?? this.readingCount,
      pidCodes: pidCodes ?? this.pidCodes,
      notes: notes ?? this.notes,
    );
  }

  @override
  String toString() =>
      'LoggingSession($vehicleName, $status, ${durationFormatted}, $readingCount readings)';
}
