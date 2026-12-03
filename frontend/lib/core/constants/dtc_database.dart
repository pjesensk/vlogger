/// Built-in DTC description lookup database.
///
/// Contains human-readable descriptions for common OBD-II Diagnostic
/// Trouble Codes. This covers the most common SAE-standard P0xxx codes
/// that are relevant to the target vehicles (Lada Niva, BMW M140i).
///
/// For codes not found in this database, [getDescription] returns null
/// and the UI displays just the raw code.
///
/// Verifies: FR-203, FR-204
class DtcDatabase {
  DtcDatabase._();

  /// Look up the description for a given DTC code.
  ///
  /// Returns null if the code is not in the database.
  static String? getDescription(String code) {
    return _descriptions[code.toUpperCase()];
  }

  /// Returns the system/subsystem hint for a DTC code.
  ///
  /// Based on the 3rd character of the code:
  /// - P0[1-2]xx: Fuel and Air Metering
  /// - P03xx: Ignition System
  /// - P04xx: Emission Controls
  /// - P05xx: Vehicle Speed / Idle Control
  /// - P06xx: Computer / Output Circuit
  /// - P07xx: Transmission
  static String? getSubsystem(String code) {
    if (code.length < 4) return null;
    final upper = code.toUpperCase();
    if (!upper.startsWith('P0')) return null;

    final thirdChar = upper[2];
    return switch (thirdChar) {
      '1' => 'Fuel and Air Metering',
      '2' => 'Fuel and Air Metering (Injector)',
      '3' => 'Ignition System / Misfire',
      '4' => 'Auxiliary Emission Controls',
      '5' => 'Vehicle Speed / Idle Control',
      '6' => 'Computer / Output Circuit',
      '7' => 'Transmission',
      _ => null,
    };
  }

  // --- Common P0xxx codes (SAE standard) ---
  //
  // This is a curated subset focusing on codes commonly seen on
  // European vehicles (BMW, Lada/VAZ) and general OBD-II.

  static const Map<String, String> _descriptions = {
    // --- Fuel and Air Metering ---
    'P0100': 'Mass Air Flow (MAF) Circuit Malfunction',
    'P0101': 'Mass Air Flow (MAF) Circuit Range/Performance',
    'P0102': 'Mass Air Flow (MAF) Circuit Low Input',
    'P0103': 'Mass Air Flow (MAF) Circuit High Input',
    'P0104': 'Mass Air Flow (MAF) Circuit Intermittent',
    'P0105': 'Manifold Absolute Pressure (MAP) Circuit Malfunction',
    'P0106': 'MAP/Barometric Pressure Circuit Range/Performance',
    'P0107': 'MAP/Barometric Pressure Circuit Low Input',
    'P0108': 'MAP/Barometric Pressure Circuit High Input',
    'P0110': 'Intake Air Temperature (IAT) Circuit Malfunction',
    'P0111': 'IAT Circuit Range/Performance',
    'P0112': 'IAT Circuit Low Input',
    'P0113': 'IAT Circuit High Input',
    'P0115': 'Engine Coolant Temperature (ECT) Circuit Malfunction',
    'P0116': 'ECT Circuit Range/Performance',
    'P0117': 'ECT Circuit Low Input',
    'P0118': 'ECT Circuit High Input',
    'P0120': 'Throttle Position Sensor (TPS) Circuit Malfunction',
    'P0121': 'TPS Circuit Range/Performance',
    'P0122': 'TPS Circuit Low Input',
    'P0123': 'TPS Circuit High Input',
    'P0125': 'Insufficient Coolant Temperature for Closed Loop',
    'P0128': 'Coolant Thermostat Below Regulating Temperature',
    'P0130': 'O2 Sensor Circuit Malfunction (Bank 1, Sensor 1)',
    'P0131': 'O2 Sensor Circuit Low Voltage (B1S1)',
    'P0132': 'O2 Sensor Circuit High Voltage (B1S1)',
    'P0133': 'O2 Sensor Circuit Slow Response (B1S1)',
    'P0134': 'O2 Sensor Circuit No Activity Detected (B1S1)',
    'P0135': 'O2 Sensor Heater Circuit Malfunction (B1S1)',
    'P0136': 'O2 Sensor Circuit Malfunction (Bank 1, Sensor 2)',
    'P0137': 'O2 Sensor Circuit Low Voltage (B1S2)',
    'P0138': 'O2 Sensor Circuit High Voltage (B1S2)',
    'P0139': 'O2 Sensor Circuit Slow Response (B1S2)',
    'P0140': 'O2 Sensor Circuit No Activity Detected (B1S2)',
    'P0141': 'O2 Sensor Heater Circuit Malfunction (B1S2)',
    'P0150': 'O2 Sensor Circuit Malfunction (Bank 2, Sensor 1)',
    'P0151': 'O2 Sensor Circuit Low Voltage (B2S1)',
    'P0152': 'O2 Sensor Circuit High Voltage (B2S1)',
    'P0153': 'O2 Sensor Circuit Slow Response (B2S1)',
    'P0154': 'O2 Sensor Circuit No Activity Detected (B2S1)',
    'P0155': 'O2 Sensor Heater Circuit Malfunction (B2S1)',
    'P0170': 'Fuel Trim Malfunction (Bank 1)',
    'P0171': 'System Too Lean (Bank 1)',
    'P0172': 'System Too Rich (Bank 1)',
    'P0173': 'Fuel Trim Malfunction (Bank 2)',
    'P0174': 'System Too Lean (Bank 2)',
    'P0175': 'System Too Rich (Bank 2)',

    // --- Fuel and Air Metering (Injector) ---
    'P0200': 'Injector Circuit Malfunction',
    'P0201': 'Injector Circuit Malfunction - Cylinder 1',
    'P0202': 'Injector Circuit Malfunction - Cylinder 2',
    'P0203': 'Injector Circuit Malfunction - Cylinder 3',
    'P0204': 'Injector Circuit Malfunction - Cylinder 4',
    'P0205': 'Injector Circuit Malfunction - Cylinder 5',
    'P0206': 'Injector Circuit Malfunction - Cylinder 6',
    'P0217': 'Engine Overtemperature Condition',
    'P0218': 'Transmission Over Temperature Condition',
    'P0219': 'Engine Overspeed Condition',
    'P0220': 'Throttle/Pedal Position Sensor B Circuit',
    'P0221': 'Throttle/Pedal Position Sensor B Range/Performance',
    'P0222': 'Throttle/Pedal Position Sensor B Low',
    'P0223': 'Throttle/Pedal Position Sensor B High',
    'P0230': 'Fuel Pump Primary Circuit Malfunction',
    'P0234': 'Turbocharger/Supercharger Overboost Condition',
    'P0235': 'Turbocharger Boost Sensor A Circuit',
    'P0236': 'Turbocharger Boost Sensor A Range/Performance',
    'P0243': 'Turbocharger Wastegate Solenoid A',
    'P0244': 'Turbocharger Wastegate Solenoid A Range/Performance',
    'P0245': 'Turbocharger Wastegate Solenoid A Low',
    'P0246': 'Turbocharger Wastegate Solenoid A High',
    'P0299': 'Turbocharger/Supercharger Underboost',

    // --- Ignition System / Misfire ---
    'P0300': 'Random/Multiple Cylinder Misfire Detected',
    'P0301': 'Cylinder 1 Misfire Detected',
    'P0302': 'Cylinder 2 Misfire Detected',
    'P0303': 'Cylinder 3 Misfire Detected',
    'P0304': 'Cylinder 4 Misfire Detected',
    'P0305': 'Cylinder 5 Misfire Detected',
    'P0306': 'Cylinder 6 Misfire Detected',
    'P0313': 'Misfire Detected with Low Fuel',
    'P0325': 'Knock Sensor 1 Circuit Malfunction (Bank 1)',
    'P0326': 'Knock Sensor 1 Range/Performance (Bank 1)',
    'P0327': 'Knock Sensor 1 Circuit Low Input (Bank 1)',
    'P0328': 'Knock Sensor 1 Circuit High Input (Bank 1)',
    'P0330': 'Knock Sensor 2 Circuit Malfunction (Bank 2)',
    'P0335': 'Crankshaft Position Sensor A Circuit Malfunction',
    'P0336': 'Crankshaft Position Sensor A Range/Performance',
    'P0340': 'Camshaft Position Sensor Circuit Malfunction (Bank 1)',
    'P0341': 'Camshaft Position Sensor Range/Performance (Bank 1)',
    'P0345': 'Camshaft Position Sensor Circuit Malfunction (Bank 2)',

    // --- Auxiliary Emission Controls ---
    'P0400': 'Exhaust Gas Recirculation (EGR) Flow Malfunction',
    'P0401': 'EGR Flow Insufficient Detected',
    'P0402': 'EGR Flow Excessive Detected',
    'P0410': 'Secondary Air Injection System Malfunction',
    'P0411': 'Secondary Air Injection System Incorrect Flow',
    'P0420': 'Catalyst System Efficiency Below Threshold (Bank 1)',
    'P0421': 'Warm Up Catalyst Efficiency Below Threshold (Bank 1)',
    'P0430': 'Catalyst System Efficiency Below Threshold (Bank 2)',
    'P0440': 'Evaporative Emission Control System Malfunction',
    'P0441': 'EVAP System Incorrect Purge Flow',
    'P0442': 'EVAP System Leak Detected (Small Leak)',
    'P0443': 'EVAP Purge Control Valve Circuit Malfunction',
    'P0446': 'EVAP Vent Control Circuit Malfunction',
    'P0455': 'EVAP System Leak Detected (Large Leak)',
    'P0456': 'EVAP System Leak Detected (Very Small Leak)',

    // --- Vehicle Speed / Idle Control ---
    'P0500': 'Vehicle Speed Sensor Malfunction',
    'P0501': 'Vehicle Speed Sensor Range/Performance',
    'P0505': 'Idle Control System Malfunction',
    'P0506': 'Idle Control System RPM Lower Than Expected',
    'P0507': 'Idle Control System RPM Higher Than Expected',
    'P0510': 'Closed Throttle Position Switch Malfunction',
    'P0520': 'Engine Oil Pressure Sensor Circuit Malfunction',
    'P0521': 'Engine Oil Pressure Sensor Range/Performance',
    'P0522': 'Engine Oil Pressure Sensor Low',
    'P0523': 'Engine Oil Pressure Sensor High',
    'P0562': 'System Voltage Low',
    'P0563': 'System Voltage High',

    // --- Computer / Output Circuit ---
    'P0600': 'Serial Communication Link Malfunction',
    'P0601': 'Internal Control Module Memory Check Sum Error',
    'P0602': 'Control Module Programming Error',
    'P0603': 'Internal Control Module KAM Error',
    'P0604': 'Internal Control Module RAM Error',
    'P0605': 'Internal Control Module ROM Error',
    'P0606': 'PCM Processor Fault',

    // --- Transmission ---
    'P0700': 'Transmission Control System Malfunction',
    'P0705': 'Transmission Range Sensor Circuit Malfunction',
    'P0710': 'Transmission Fluid Temperature Sensor Circuit',
    'P0715': 'Input/Turbine Speed Sensor Circuit Malfunction',
    'P0720': 'Output Speed Sensor Circuit Malfunction',
    'P0725': 'Engine Speed Input Circuit Malfunction',
    'P0730': 'Incorrect Gear Ratio',
    'P0740': 'Torque Converter Clutch Circuit Malfunction',
    'P0750': 'Shift Solenoid A Malfunction',
    'P0755': 'Shift Solenoid B Malfunction',
    'P0760': 'Shift Solenoid C Malfunction',

    // --- Common Chassis codes ---
    'C0035': 'Left Front Wheel Speed Sensor Circuit',
    'C0040': 'Right Front Wheel Speed Sensor Circuit',
    'C0045': 'Left Rear Wheel Speed Sensor Circuit',
    'C0050': 'Right Rear Wheel Speed Sensor Circuit',
    'C0060': 'Left Front ABS Solenoid Circuit',
    'C0065': 'Right Front ABS Solenoid Circuit',
    'C0070': 'Left Rear ABS Solenoid Circuit',
    'C0075': 'Right Rear ABS Solenoid Circuit',

    // --- Common Body codes ---
    'B0001': 'Driver Frontal Stage 1 Deployment Control',
    'B0002': 'Driver Frontal Stage 2 Deployment Control',
    'B0100': 'Electronic Frontal Sensor 1',
    'B1000': 'ECU Malfunction (Internal)',
    'B1001': 'Option Configuration Error',

    // --- Common Network codes ---
    'U0001': 'High Speed CAN Communication Bus',
    'U0100': 'Lost Communication with ECM/PCM A',
    'U0101': 'Lost Communication with TCM',
    'U0102': 'Lost Communication with Transfer Case Module',
    'U0103': 'Lost Communication with Gear Shift Module',
    'U0121': 'Lost Communication with ABS Module',
    'U0122': 'Lost Communication with Vehicle Dynamics Module',
    'U0140': 'Lost Communication with Body Control Module',
    'U0141': 'Lost Communication with Body Control Module A',
    'U0151': 'Lost Communication with Restraints Module',
    'U0155': 'Lost Communication with Instrument Panel Module',
    'U0164': 'Lost Communication with HVAC Module',
    'U0300': 'Internal Control Module Software Incompatibility',
    'U0401': 'Invalid Data Received from ECM/PCM',
    'U0426': 'Invalid Data Received from Steering Angle Sensor',
  };
}
