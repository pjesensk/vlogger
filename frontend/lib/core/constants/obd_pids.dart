/// Standard OBD-II PID definitions (Mode 01).
///
/// Reference: https://en.wikipedia.org/wiki/OBD-II_PIDs
class ObdPids {
  ObdPids._();

  // --- Engine ---
  static const String engineRpm = '0C';
  static const String vehicleSpeed = '0D';
  static const String throttlePosition = '11';
  static const String engineLoad = '04';
  static const String timingAdvance = '0E';

  // --- Temperature ---
  static const String coolantTemp = '05';
  static const String intakeAirTemp = '0F';
  static const String ambientAirTemp = '46';

  // --- Fuel ---
  static const String fuelPressure = '0A';
  static const String fuelLevel = '2F';
  static const String fuelType = '51';

  // --- Pressure ---
  static const String intakeManifoldPressure = '0B';
  static const String barometricPressure = '33';

  // --- Electrical ---
  static const String controlModuleVoltage = '42';

  // --- Diagnostics ---
  static const String distanceSinceDtcCleared = '31';
  static const String runtimeSinceEngineStart = '1F';
  static const String monitorStatus = '01';

  /// Supported PIDs query — returns bitmask of PIDs 01-20.
  static const String supportedPids0120 = '00';

  /// Supported PIDs query — returns bitmask of PIDs 21-40.
  static const String supportedPids2140 = '20';

  /// Supported PIDs query — returns bitmask of PIDs 41-60.
  static const String supportedPids4160 = '40';
}

/// OBD-II Modes
class ObdModes {
  ObdModes._();

  /// Show current data (live telemetry)
  static const String currentData = '01';

  /// Show freeze frame data
  static const String freezeFrame = '02';

  /// Show stored Diagnostic Trouble Codes
  static const String readDtc = '03';

  /// Clear Diagnostic Trouble Codes and stored values
  static const String clearDtc = '04';

  /// Show pending Diagnostic Trouble Codes
  static const String pendingDtc = '07';

  /// Vehicle information (VIN, calibration ID, etc.)
  static const String vehicleInfo = '09';

  /// BMW Extended diagnostics (Mode 22)
  static const String extendedDiagnostics = '22';
}
