/// Represents a vehicle profile loaded from YAML configuration.
///
/// Vehicle profiles define which PIDs to query and how to parse responses.
/// See: assets/vehicle_profiles/*.yaml
class VehicleProfile {
  final String name;
  final int? year;
  final String protocol;
  final List<PidDefinition> standardPids;
  final List<PidDefinition> extendedPids;
  final LoggingConfig logging;

  const VehicleProfile({
    required this.name,
    this.year,
    this.protocol = 'auto',
    required this.standardPids,
    this.extendedPids = const [],
    this.logging = const LoggingConfig(),
  });
}

/// Defines how to query and parse a single OBD-II PID.
class PidDefinition {
  /// PID code (hex string, e.g. "0C" for RPM).
  final String pid;

  /// Human-readable name.
  final String name;

  /// Unit of measurement (e.g. "rpm", "km/h", "°C").
  final String unit;

  /// Formula to convert raw bytes A, B, C, D to engineering value.
  /// e.g. "((A*256)+B)/4" for RPM.
  final String formula;

  /// Minimum expected value (for gauge display).
  final double min;

  /// Maximum expected value (for gauge display).
  final double max;

  const PidDefinition({
    required this.pid,
    required this.name,
    required this.unit,
    required this.formula,
    this.min = 0,
    this.max = 255,
  });
}

/// Logging configuration from vehicle profile.
class LoggingConfig {
  /// Default polling frequency in Hz.
  final int defaultFrequencyHz;

  /// Maximum allowed polling frequency in Hz.
  final int maxFrequencyHz;

  const LoggingConfig({
    this.defaultFrequencyHz = 5,
    this.maxFrequencyHz = 10,
  });
}
