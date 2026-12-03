/// Represents a Diagnostic Trouble Code (DTC) read from a vehicle ECU.
///
/// DTCs are 5-character codes (e.g., P0133) composed of:
/// - Category letter (P=Powertrain, B=Body, C=Chassis, U=Network)
/// - Sub-category digit (0=SAE standard, 1=manufacturer-specific)
/// - 3-digit fault code
///
/// Verifies: FR-201, FR-203, FR-204
class Dtc {
  /// Full DTC code string (e.g., "P0133").
  final String code;

  /// Human-readable description (e.g., "O2 Sensor Circuit Slow Response").
  /// May be null if code is not in the lookup database.
  final String? description;

  /// DTC category derived from the first character.
  final DtcCategory category;

  /// Whether this is a stored (confirmed) or pending DTC.
  final DtcStatus status;

  const Dtc({
    required this.code,
    this.description,
    required this.category,
    this.status = DtcStatus.stored,
  });

  @override
  String toString() => '$code${description != null ? ': $description' : ''}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Dtc &&
          runtimeType == other.runtimeType &&
          code == other.code &&
          status == other.status;

  @override
  int get hashCode => code.hashCode ^ status.hashCode;
}

/// DTC category — derived from the first character of the code.
///
/// Verifies: FR-204
enum DtcCategory {
  /// Powertrain (P0xxx, P1xxx, P2xxx, P3xxx)
  powertrain('P', 'Powertrain'),

  /// Body (B0xxx, B1xxx, B2xxx, B3xxx)
  body('B', 'Body'),

  /// Chassis (C0xxx, C1xxx, C2xxx, C3xxx)
  chassis('C', 'Chassis'),

  /// Network/Communication (U0xxx, U1xxx, U2xxx, U3xxx)
  network('U', 'Network');

  final String prefix;
  final String displayName;

  const DtcCategory(this.prefix, this.displayName);
}

/// DTC status — whether the code is confirmed or pending.
enum DtcStatus {
  /// Stored/confirmed DTC (read via Mode 03).
  stored,

  /// Pending DTC — detected but not yet confirmed (read via Mode 07).
  pending,
}

/// Record of a DTC event (read or clear operation).
///
/// Verifies: FR-207
class DtcEvent {
  /// Timestamp of the event.
  final DateTime timestamp;

  /// Type of operation performed.
  final DtcEventType type;

  /// DTCs involved in this event (for read events).
  final List<Dtc> dtcs;

  const DtcEvent({
    required this.timestamp,
    required this.type,
    this.dtcs = const [],
  });
}

/// Type of DTC event for logging.
enum DtcEventType {
  /// DTCs were read from the ECU.
  read,

  /// DTCs were cleared from the ECU.
  cleared,
}
