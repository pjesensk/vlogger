import 'dart:async';
import 'dart:math';

import 'bluetooth_datasource.dart';
import 'simulator_sensor_data.dart';

/// Simulated ELM327 datasource for testing without physical hardware.
///
/// Provides a single simulated OBD device (`OBD-SIM`) whose behavior is
/// controlled by the selected vehicle profile (set via [selectedProfile]).
///
/// Supported profiles:
/// - **bmw_m140i.yaml**: Turbocharged, highway capable, voltage anomaly scenario
/// - **lada_niva.yaml**: Naturally aspirated, off-road, coolant overheat scenario
/// - **chevrolet_lacetti.yaml**: NA gasoline, idle instability scenario
///
/// Each profile produces vehicle-specific:
/// - Telemetry values (different RPM ranges, boost presence, engine load)
/// - DTC codes (BMW: misfire/lean, Lada: overheat/low voltage,
///   Lacetti: IAC/lean/MAP)
/// - Trip simulation phases
///
/// Verifies: G.2e (Mobile integration test without hardware)
class SimulatorElm327Datasource
    with SimulatorSensorData
    implements BluetoothDatasource {
  final StreamController<String> _incomingController =
      StreamController<String>.broadcast();

  bool _connected = false;
  bool _dtcsCleared = false;
  int _queryCount = 0;
  String _connectedAddress = '';
  final Random _random = Random(42); // deterministic seed for reproducibility

  @override
  String get connectedAddress => _connectedAddress;

  /// Simulated response delay to mimic real ELM327 latency (ms).
  final int responseDelayMs;

  /// Trip phase progression: advances every N queries.
  static const int _queriesPerPhase = 30;

  /// The currently selected vehicle profile filename (e.g. 'bmw_m140i.yaml').
  /// Set by the connection flow after the user picks a profile.
  String _selectedProfile = 'bmw_m140i.yaml';

  SimulatorElm327Datasource({this.responseDelayMs = 50});

  /// Set the vehicle profile that controls simulator behavior.
  /// Call this before connecting to configure which telemetry scenario to use.
  set selectedProfile(String profileFilename) {
    _selectedProfile = profileFilename;
  }

  /// Whether the selected profile is a BMW-type vehicle.
  bool get _isBmw => _selectedProfile.contains('bmw');

  /// Whether the selected profile is a Lada-type vehicle.
  bool get _isLada => _selectedProfile.contains('lada');

  /// Whether the selected profile is a Lacetti-type vehicle.
  bool get _isLacetti => _selectedProfile.contains('lacetti');

  /// Vehicle ID for the connected device (matches backend data format).
  String get vehicleId => _selectedProfile.replaceAll('.yaml', '');

  @override
  Stream<BluetoothDeviceInfo> discoverDevices() async* {
    // Simulate a short scan delay
    await Future.delayed(const Duration(milliseconds: 500));

    yield const BluetoothDeviceInfo(
      name: 'OBD-SIM',
      address: '00:00:00:00:00:01',
      isBonded: true,
    );
  }

  @override
  Future<void> connect(String address) async {
    // Simulate connection handshake delay
    await Future.delayed(const Duration(milliseconds: 800));
    _connected = true;
    _connectedAddress = address;
    _queryCount = 0;
    _dtcsCleared = false;
  }

  @override
  Future<void> disconnect() async {
    await Future.delayed(const Duration(milliseconds: 200));
    _connected = false;
    _connectedAddress = '';
  }

  @override
  Future<void> send(String data) async {
    if (!_connected) {
      throw StateError('Simulator: Not connected');
    }

    // Strip trailing \r if present (the real impl adds it, but we parse without)
    final command = data.trim().toUpperCase();

    // Simulate ELM327 processing delay
    await Future.delayed(Duration(milliseconds: responseDelayMs));

    final response = _generateResponse(command);
    _incomingController.add(response);
  }

  @override
  Stream<String> get incomingData => _incomingController.stream;

  @override
  bool get isConnected => _connected;

  /// Dispose resources.
  void dispose() {
    _incomingController.close();
  }

  // ---------------------------------------------------------------------------
  // Response Generation
  // ---------------------------------------------------------------------------

  String _generateResponse(String command) {
    // AT commands (initialization)
    if (command.startsWith('AT')) {
      return _handleAtCommand(command);
    }

    // OBD-II Mode commands
    if (command.startsWith('01')) {
      _queryCount++;
      return _handleMode01(command);
    }
    if (command == '03') {
      return _handleMode03();
    }
    if (command == '04') {
      return _handleMode04();
    }
    if (command == '07') {
      return _handleMode07();
    }

    // Unknown command
    return '?';
  }

  /// Simple AT commands that always return 'OK' regardless of vehicle profile.
  static const _simpleAtCommands = <String>{
    'ATE0', 'ATE1', // Echo off/on
    'ATL0', 'ATL1', // Linefeeds off/on
    'ATS0', 'ATS1', // Spaces off/on
    'ATSP0', // Auto protocol
    'ATH0', 'ATH1', // Headers off/on
  };

  /// Handle AT (Attention) commands — ELM327 configuration.
  String _handleAtCommand(String command) {
    if (_simpleAtCommands.contains(command) || command.startsWith('ATSP')) {
      return 'OK';
    }
    return _getProfileSpecificAtResponse(command);
  }

  /// Returns profile-specific AT command responses (ATZ, ATRV, ATDP).
  String _getProfileSpecificAtResponse(String command) {
    switch (command) {
      case 'ATZ':
        if (_isBmw) return 'ELM327 v1.5 (OBD-SIM-BMW)';
        if (_isLacetti) return 'ELM327 v1.5 (OBD-SIM-LACETTI)';
        return 'ELM327 v1.5 (OBD-SIM-LADA)';
      case 'ATRV':
        if (_isBmw) return '14.2V';
        if (_isLacetti) return '14.0V';
        return '13.8V';
      case 'ATDP':
        if (_isBmw) return 'AUTO, ISO 15765-4 (CAN 11/500)';
        if (_isLacetti) return 'AUTO, ISO 15765-4 (CAN 11/500)';
        return 'AUTO, ISO 9141-2';
      default:
        return 'OK';
    }
  }

  /// Handle Mode 01 — request current powertrain data.
  String _handleMode01(String command) {
    // Extract PID from command (e.g., "0100" → PID "00")
    final pid = command.substring(2).padLeft(2, '0');

    // Supported PIDs bitmask responses
    final supported = _getSupportedPidsBitmask(pid);
    if (supported != null) return supported;

    // Sensor data responses
    return _getSensorResponse(pid);
  }

  /// Returns supported PIDs bitmask response, or null if not a bitmask PID.
  String? _getSupportedPidsBitmask(String pid) {
    switch (pid) {
      case '00':
        // BMW: supports 01-20 including MAF (10), excludes fuel trims (06/07)
        // Lada: same as BMW but no MAF
        // Lacetti: supports fuel trims (06/07), MAF (10), O2 sensors (14/15)
        if (_isBmw) return '41 00 BE 3E B8 11';
        if (_isLacetti) return '41 00 BE 7F B8 13';
        return '41 00 BE 3E 80 11';
      case '20':
        if (_isLacetti) return '41 20 80 01 00 01';
        return '41 20 80 01 00 01';
      case '40':
        if (_isLacetti) return '41 40 7A 1C 80 00';
        return '41 40 7A 1C 00 00';
      default:
        return null;
    }
  }

  /// Returns simulated sensor data for a given PID.
  /// Dispatches to specific encoder methods to keep complexity low.
  String _getSensorResponse(String pid) {
    final handler = _pidHandlers[pid];
    if (handler != null) return handler();
    return 'NO DATA';
  }

  /// PID response dispatch table — maps PID hex codes to response generators.
  late final Map<String, String Function()> _pidHandlers = {
    '04': _encodePidEngineLoad,
    '05': _encodePidCoolantTemp,
    '06': _encodePidShortTermFuelTrim,
    '07': _encodePidLongTermFuelTrim,
    '0B': () => '41 0B ${_hex(_simulateIntakePressure().toInt())}',
    '0C': () => _encodeTwoByte('0C', (_simulateRpm() * 4).toInt()),
    '0D': () => '41 0D ${_hex(_simulateSpeed().toInt())}',
    '0E': _encodePidTimingAdvance,
    '0F': _encodePidIntakeTemp,
    '10': _encodePidMaf,
    '11': _encodePidThrottle,
    '14': _encodePidO2B1S1,
    '15': _encodePidO2B1S2,
    '2F': _encodePidFuelLevel,
    '42': () => _encodeTwoByte('42', (_simulateVoltage() * 1000).toInt()),
    '45': _encodePidRelativeThrottle,
    '46': _encodePidAmbientTemp,
  };

  String _encodePidEngineLoad() {
    final byte = (_simulateEngineLoad() * 255 / 100).clamp(0, 255).toInt();
    return '41 04 ${_hex(byte)}';
  }

  String _encodePidCoolantTemp() {
    final temp = _simulateCoolantTemp();
    return '41 05 ${_hex((temp + 40).clamp(0, 255).toInt())}';
  }

  String _encodePidShortTermFuelTrim() {
    final stft = _simulateShortTermFuelTrim();
    final byte = ((stft * 128 / 100) + 128).clamp(0, 255).toInt();
    return '41 06 ${_hex(byte)}';
  }

  String _encodePidLongTermFuelTrim() {
    final ltft = _simulateLongTermFuelTrim();
    final byte = ((ltft * 128 / 100) + 128).clamp(0, 255).toInt();
    return '41 07 ${_hex(byte)}';
  }

  String _encodePidTimingAdvance() {
    final timing = 10 + _noise(5);
    final byte = ((timing + 64) * 2).clamp(0, 255).toInt();
    return '41 0E ${_hex(byte)}';
  }

  String _encodePidIntakeTemp() {
    final temp = _simulateIntakeTemp();
    return '41 0F ${_hex((temp + 40).clamp(0, 255).toInt())}';
  }

  String _encodePidMaf() {
    if (_isLada) return 'NO DATA';
    return _encodeTwoByte('10', (_simulateMaf() * 100).toInt());
  }

  String _encodePidThrottle() {
    final byte = (_simulateThrottle() * 255 / 100).clamp(0, 255).toInt();
    return '41 11 ${_hex(byte)}';
  }

  String _encodePidO2B1S1() {
    final byte = (_simulateO2SensorB1S1() * 200).clamp(0, 255).toInt();
    return '41 14 ${_hex(byte)} FF';
  }

  String _encodePidO2B1S2() {
    final byte = ((0.6 + _noise(0.1)) * 200).clamp(0, 255).toInt();
    return '41 15 ${_hex(byte)} FF';
  }

  String _encodePidFuelLevel() {
    final fuel = _isBmw
        ? 62 + _noise(2)
        : (_isLacetti ? 55 + _noise(2) : 45 + _noise(3));
    return '41 2F ${_hex((fuel * 255 / 100).clamp(0, 255).toInt())}';
  }

  String _encodePidRelativeThrottle() {
    final byte = (_simulateThrottle() * 255 / 100).clamp(0, 255).toInt();
    return '41 45 ${_hex(byte)}';
  }

  String _encodePidAmbientTemp() {
    final temp = 22 + _noise(3);
    return '41 46 ${_hex((temp + 40).clamp(0, 255).toInt())}';
  }

  /// Encode a two-byte Mode 01 response.
  String _encodeTwoByte(String pid, int rawValue) {
    final a = (rawValue >> 8) & 0xFF;
    final b = rawValue & 0xFF;
    return '41 $pid ${_hex(a)} ${_hex(b)}';
  }

  /// Handle Mode 03 — read stored DTCs.
  String _handleMode03() {
    if (_dtcsCleared) {
      return '43 00'; // No DTCs
    }

    if (_isBmw) {
      // BMW DTCs:
      // P0300 (Random/Multiple Cylinder Misfire) → encoded: 03 00
      // P0171 (System Too Lean Bank 1) → encoded: 01 71
      return '43 02 03 00 01 71';
    } else if (_isLacetti) {
      // Lacetti DTCs (idle issue):
      // P0505 (Idle Air Control System) → encoded: 05 05
      // P0171 (System Too Lean Bank 1) → encoded: 01 71
      return '43 02 05 05 01 71';
    } else {
      // Lada DTCs:
      // P0217 (Engine Overtemp) → encoded: 02 17
      // P0562 (System Voltage Low) → encoded: 05 62
      return '43 02 02 17 05 62';
    }
  }

  /// Handle Mode 04 — clear DTCs.
  String _handleMode04() {
    _dtcsCleared = true;
    return '44'; // Positive response
  }

  /// Handle Mode 07 — read pending DTCs.
  String _handleMode07() {
    if (_dtcsCleared) {
      return '47 00'; // No pending DTCs
    }

    if (_isBmw) {
      // BMW pending: P0420 (Catalyst Efficiency Below Threshold)
      return '47 01 04 20';
    } else if (_isLacetti) {
      // Lacetti pending: P0107 (MAP Sensor Circuit Low Input)
      return '47 01 01 07';
    } else {
      // Lada pending: P0118 (Coolant Temp Sensor High)
      return '47 01 01 18';
    }
  }

  // ---------------------------------------------------------------------------
  // Mixin bridge — SimulatorSensorData required getters
  // ---------------------------------------------------------------------------

  @override
  SimulatedVehicleType get vehicleType {
    if (_isBmw) return SimulatedVehicleType.bmw;
    if (_isLacetti) return SimulatedVehicleType.lacetti;
    return SimulatedVehicleType.lada;
  }

  @override
  bool get isBmwProfile => _isBmw;

  @override
  int get currentPhase => (_queryCount ~/ _queriesPerPhase).clamp(0, 4);

  @override
  Random get rng => _random;

  // ---------------------------------------------------------------------------
  // Private helpers delegating to mixin
  // ---------------------------------------------------------------------------

  double _simulateRpm() => simulateRpm();
  double _simulateSpeed() => simulateSpeed();
  double _simulateCoolantTemp() => simulateCoolantTemp();
  double _simulateThrottle() => simulateThrottle();
  double _simulateIntakePressure() => simulateIntakePressure();
  double _simulateIntakeTemp() => simulateIntakeTemp();
  double _simulateMaf() => simulateMaf();
  double _simulateVoltage() => simulateVoltage();
  double _simulateEngineLoad() => simulateEngineLoad();
  double _simulateShortTermFuelTrim() => simulateShortTermFuelTrim();
  double _simulateLongTermFuelTrim() => simulateLongTermFuelTrim();
  double _simulateO2SensorB1S1() => simulateO2SensorB1S1();

  /// Generate small random noise around zero with given amplitude.
  double _noise(double amplitude) {
    return (_random.nextDouble() * 2 - 1) * amplitude;
  }

  /// Convert integer to 2-character uppercase hex string.
  String _hex(int value) {
    return value.toRadixString(16).padLeft(2, '0').toUpperCase();
  }
}
