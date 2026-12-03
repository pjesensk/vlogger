/// Telemetry reading entity — a single data point from OBD-II.
///
/// Implements: FR-301 (query real-time vehicle data via Mode 01)
/// Implements: FR-309 (timestamp all telemetry readings with ms precision)
library;

/// Represents a single telemetry reading from the vehicle.
class TelemetryReading {
  /// Unique identifier (for database storage).
  final int? id;

  /// Session this reading belongs to.
  final int sessionId;

  /// PID code (hex string, e.g. "0C" for RPM).
  final String pidCode;

  /// Human-readable PID name.
  final String pidName;

  /// Computed engineering value.
  final double value;

  /// Unit of measurement.
  final String unit;

  /// Timestamp with millisecond precision (FR-309).
  final DateTime timestamp;

  /// Raw hex bytes from ELM327 (for debugging/reprocessing).
  final String? rawHex;

  const TelemetryReading({
    this.id,
    required this.sessionId,
    required this.pidCode,
    required this.pidName,
    required this.value,
    required this.unit,
    required this.timestamp,
    this.rawHex,
  });

  @override
  String toString() =>
      'TelemetryReading($pidName: ${value.toStringAsFixed(2)} $unit @ $timestamp)';
}
