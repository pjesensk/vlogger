/// ELM327 AT command constants for adapter initialization and configuration.
///
/// Reference: ELM327 datasheet v2.1
class Elm327Commands {
  Elm327Commands._();

  // --- Initialization Sequence ---

  /// Reset the ELM327 to default settings.
  /// Expected response: "ELM327 v2.1" (or similar version string)
  static const String reset = 'ATZ';

  /// Turn echo off (don't echo commands back).
  /// Expected response: "OK"
  static const String echoOff = 'ATE0';

  /// Turn echo on.
  static const String echoOn = 'ATE1';

  /// Turn linefeeds off.
  /// Expected response: "OK"
  static const String linefeedsOff = 'ATL0';

  /// Turn spaces off in responses.
  /// Expected response: "OK"
  static const String spacesOff = 'ATS0';

  /// Turn spaces on in responses.
  static const String spacesOn = 'ATS1';

  /// Set protocol to automatic.
  /// Expected response: "OK"
  static const String protocolAuto = 'ATSP0';

  /// Turn headers on (include address bytes).
  static const String headersOn = 'ATH1';

  /// Turn headers off.
  static const String headersOff = 'ATH0';

  /// Set adaptive timing to auto (mode 1).
  static const String adaptiveTimingAuto = 'ATAT1';

  /// Set timeout (multiply by 4ms). E.g. ATST32 = 200ms timeout.
  static const String setTimeout = 'ATST';

  // --- Status ---

  /// Read the input voltage (battery voltage).
  /// Response: e.g. "14.2V"
  static const String readVoltage = 'ATRV';

  /// Display current protocol (human-readable).
  static const String describeProtocol = 'ATDP';

  /// Display current protocol number.
  static const String describeProtocolNumber = 'ATDPN';

  /// Read device identifier string.
  static const String readId = 'ATI';

  // --- Flow Control ---

  /// Cancel current operation / abort.
  /// Can be sent as a single character during a long response.
  static const String cancel = '\r';

  // --- Response Tokens ---

  /// Prompt character indicating ELM327 is ready for next command.
  static const String prompt = '>';

  /// Response indicating command was accepted.
  static const String ok = 'OK';

  /// Response indicating no data available for requested PID.
  static const String noData = 'NO DATA';

  /// Response indicating bus initialization error.
  static const String busInitError = 'BUS INIT: ...ERROR';

  /// Response indicating unable to connect to vehicle.
  static const String unableToConnect = 'UNABLE TO CONNECT';

  /// Response indicating command not understood.
  static const String unknown = '?';

  // --- Initialization Sequence (ordered) ---

  /// Default initialization sequence for new connections.
  /// Execute these in order after establishing Bluetooth SPP connection.
  static const List<String> initSequence = [
    reset,        // 1. Reset adapter
    echoOff,      // 2. Disable echo
    linefeedsOff, // 3. Disable linefeeds
    spacesOff,    // 4. Disable spaces in responses
    protocolAuto, // 5. Auto-detect vehicle protocol
  ];
}
