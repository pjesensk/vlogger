/// Utility class for parsing ELM327 responses.
///
/// Handles the various response formats from ELM327 adapters including
/// version strings, OK responses, error conditions, and hex data.
class Elm327Parser {
  Elm327Parser._();

  /// Checks if the response indicates a successful command ("OK").
  static bool isOk(String response) {
    return _clean(response).toUpperCase() == 'OK';
  }

  /// Checks if the response contains an ELM327 version identifier.
  /// Used to validate the ATZ (reset) response.
  static bool isVersionResponse(String response) {
    return _clean(response).toUpperCase().contains('ELM327');
  }

  /// Extracts the version string from an ATZ response.
  /// Returns null if no version found.
  static String? extractVersion(String response) {
    final cleaned = _clean(response);
    final match = RegExp(
      r'ELM327\s+v[\d.]+',
      caseSensitive: false,
    ).firstMatch(cleaned);
    return match?.group(0);
  }

  /// Checks if the response indicates "NO DATA" (PID not supported).
  static bool isNoData(String response) {
    return _clean(response).toUpperCase().contains('NO DATA');
  }

  /// Checks if the response indicates a bus initialization error.
  static bool isBusError(String response) {
    final upper = _clean(response).toUpperCase();
    return upper.contains('BUS INIT') && upper.contains('ERROR');
  }

  /// Checks if the response indicates "UNABLE TO CONNECT".
  static bool isUnableToConnect(String response) {
    return _clean(response).toUpperCase().contains('UNABLE TO CONNECT');
  }

  /// Checks if the response is an error response ("?").
  static bool isUnknownCommand(String response) {
    return _clean(response).trim() == '?';
  }

  /// Checks if the response indicates any error condition.
  static bool isError(String response) {
    return isBusError(response) ||
        isUnableToConnect(response) ||
        isUnknownCommand(response);
  }

  /// Parses hex bytes from an OBD-II response string.
  ///
  /// Given a response like "410C1AF8", strips the mode+pid prefix
  /// and returns the data bytes as integers.
  ///
  /// [response] - Raw response from ELM327 (spaces already off via ATS0).
  /// [expectedMode] - Expected response mode (e.g., "41" for Mode 01 response).
  /// [expectedPid] - Expected PID (e.g., "0C" for RPM).
  ///
  /// Returns list of data bytes (A, B, C, D...) or null on parse failure.
  static List<int>? parseDataBytes(
    String response, {
    required String expectedMode,
    required String expectedPid,
  }) {
    final cleaned = _clean(response).toUpperCase().replaceAll(' ', '');

    // Expected prefix: mode + pid (e.g., "410C")
    final prefix = '${expectedMode.toUpperCase()}${expectedPid.toUpperCase()}';

    if (!cleaned.startsWith(prefix)) {
      return null;
    }

    final dataHex = cleaned.substring(prefix.length);
    if (dataHex.isEmpty || dataHex.length.isOdd) {
      return null;
    }

    try {
      final bytes = <int>[];
      for (var i = 0; i < dataHex.length; i += 2) {
        bytes.add(int.parse(dataHex.substring(i, i + 2), radix: 16));
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Cleans a raw ELM327 response by removing prompt characters,
  /// carriage returns, and leading/trailing whitespace.
  static String _clean(String response) {
    return response
        .replaceAll('>', '')
        .replaceAll('\r', '')
        .replaceAll('\n', '')
        .trim();
  }

  /// Splits a multi-line ELM327 response into individual lines.
  /// Filters out empty lines and prompt characters.
  static List<String> splitLines(String response) {
    return response
        .split(RegExp(r'[\r\n>]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
  }
}
