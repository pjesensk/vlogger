/// PID response parser — evaluates OBD-II PID formulas against raw byte data.
///
/// Implements: FR-301 (query real-time vehicle data via Mode 01)
/// Implements: FR-303-308 (specific PID parsing: speed, RPM, voltage, etc.)
/// Implements: FR-309 (timestamp all telemetry readings)
library;

import '../../domain/entities/vehicle_profile.dart';

/// A single parsed telemetry data point.
class PidReading {
  /// PID definition used for parsing.
  final PidDefinition pid;

  /// Computed engineering value (after formula evaluation).
  final double value;

  /// Raw hex bytes from ELM327 response.
  final List<int> rawBytes;

  /// Timestamp when the reading was taken (ms precision per FR-309).
  final DateTime timestamp;

  const PidReading({
    required this.pid,
    required this.value,
    required this.rawBytes,
    required this.timestamp,
  });

  @override
  String toString() =>
      'PidReading(${pid.name}: ${value.toStringAsFixed(2)} ${pid.unit})';
}

/// Parses ELM327 Mode 01 responses into engineering values.
///
/// Response format: "41 XX YY ZZ ..." where XX is the PID, YY ZZ are data bytes.
/// With spaces off (ATS0): "41XXYYZZ..."
class PidParser {
  /// Error tokens that indicate an invalid or non-data response.
  static const _errorTokens = [
    'NODATA',
    'ERROR',
    'STOPPED',
    'UNABLETOCONNECT',
    'SEARCHING',
    'BUSINIT',
  ];

  /// Check if a cleaned response represents an error/non-data state.
  bool _isErrorResponse(String cleaned) {
    if (cleaned.isEmpty || cleaned.startsWith('?')) return true;
    return _errorTokens.any(
      (token) => cleaned == token || cleaned.contains(token),
    );
  }

  /// Parse a raw ELM327 response string for a given PID definition.
  ///
  /// Returns null if the response is invalid or indicates no data.
  PidReading? parse(String response, PidDefinition pidDef) {
    final cleaned = _cleanResponse(response);
    if (_isErrorResponse(cleaned)) return null;

    final bytes = extractDataBytes(cleaned, pidDef.pid);
    if (bytes == null || bytes.isEmpty) return null;

    final value = evaluateFormula(pidDef.formula, bytes);
    if (value == null) return null;

    return PidReading(
      pid: pidDef,
      value: value,
      rawBytes: bytes,
      timestamp: DateTime.now(),
    );
  }

  /// Parse supported PIDs bitmask response (PID 00, 20, 40, etc.).
  ///
  /// Returns a set of supported PID codes (hex strings).
  Set<String> parseSupportedPids(String response, String basePid) {
    final cleaned = _cleanResponse(response);
    final bytes = extractDataBytes(cleaned, basePid);
    if (bytes == null || bytes.length < 4) return {};

    final supported = <String>{};
    final baseValue = int.parse(basePid, radix: 16);

    for (int byteIdx = 0; byteIdx < 4; byteIdx++) {
      for (int bit = 7; bit >= 0; bit--) {
        if ((bytes[byteIdx] >> bit) & 1 == 1) {
          final pidNum = baseValue + (byteIdx * 8) + (7 - bit) + 1;
          supported.add(pidNum.toRadixString(16).toUpperCase().padLeft(2, '0'));
        }
      }
    }

    return supported;
  }

  /// Clean ELM327 response: remove whitespace, CR, LF, prompt chars.
  String _cleanResponse(String response) {
    return response
        .replaceAll(RegExp(r'[\r\n>]'), '')
        .replaceAll(' ', '')
        .trim()
        .toUpperCase();
  }

  /// Extract data bytes from a Mode 01 response.
  ///
  /// Input: "410C1AF8" (response for PID 0C)
  /// Output: [0x1A, 0xF8] (the data bytes after the header)
  static List<int>? extractDataBytes(String cleaned, String pidCode) {
    // Mode 01 response prefix is "41" + PID
    final prefix = '41${pidCode.toUpperCase()}';

    // For extended PIDs (Mode 22), prefix is "62" + PID
    final extPrefix = '62${pidCode.toUpperCase()}';

    String dataHex;
    if (cleaned.startsWith(prefix)) {
      dataHex = cleaned.substring(prefix.length);
    } else if (cleaned.startsWith(extPrefix)) {
      dataHex = cleaned.substring(extPrefix.length);
    } else {
      // Try to find the response in multi-line output
      final lines = cleaned.split(RegExp(r'[0-9]+:'));
      for (final line in lines) {
        if (line.startsWith(prefix)) {
          dataHex = line.substring(prefix.length);
          return _hexToBytes(dataHex);
        }
      }
      return null;
    }

    return _hexToBytes(dataHex);
  }

  /// Convert a hex string to a list of byte values.
  static List<int> _hexToBytes(String hex) {
    final bytes = <int>[];
    for (int i = 0; i + 1 < hex.length; i += 2) {
      final byteStr = hex.substring(i, i + 2);
      final value = int.tryParse(byteStr, radix: 16);
      if (value == null) return bytes; // Stop on invalid hex
      bytes.add(value);
    }
    return bytes;
  }

  /// Evaluate a PID formula with byte variables A, B, C, D.
  ///
  /// Supported formulas:
  /// - "A" → single byte
  /// - "A-40" → offset
  /// - "((A*256)+B)/4" → two-byte with division
  /// - "(A*100)/255" → percentage
  /// - "((A*256)+B)/1000" → voltage
  /// - "(A/2)-64" → signed offset with division
  /// - "((A*256)+B)*0.1" → scaled two-byte
  /// - "((A*256)+B)*0.1-100" → scaled with offset
  static double? evaluateFormula(String formula, List<int> bytes) {
    if (bytes.isEmpty) return null;

    // Assign byte variables
    final a = bytes.isNotEmpty ? bytes[0].toDouble() : 0.0;
    final b = bytes.length > 1 ? bytes[1].toDouble() : 0.0;
    final c = bytes.length > 2 ? bytes[2].toDouble() : 0.0;
    final d = bytes.length > 3 ? bytes[3].toDouble() : 0.0;

    try {
      return _eval(formula, a, b, c, d);
    } catch (_) {
      return null;
    }
  }

  /// Simple recursive-descent expression evaluator.
  ///
  /// Supports: +, -, *, /, parentheses, decimal numbers, and variables A-D.
  static double _eval(String expr, double a, double b, double c, double d) {
    final parser = _ExpressionParser(expr.trim(), a, b, c, d);
    final result = parser.parseExpression();
    return result;
  }
}

/// Minimal recursive-descent parser for arithmetic expressions with A, B, C, D.
class _ExpressionParser {
  final String _input;
  final double _a, _b, _c, _d;
  int _pos = 0;

  _ExpressionParser(this._input, this._a, this._b, this._c, this._d);

  double parseExpression() {
    final result = _addSub();
    return result;
  }

  double _addSub() {
    var left = _mulDiv();
    while (_pos < _input.length) {
      final ch = _input[_pos];
      if (ch == '+') {
        _pos++;
        left += _mulDiv();
      } else if (ch == '-') {
        _pos++;
        left -= _mulDiv();
      } else {
        break;
      }
    }
    return left;
  }

  double _mulDiv() {
    var left = _unary();
    while (_pos < _input.length) {
      final ch = _input[_pos];
      if (ch == '*') {
        _pos++;
        left *= _unary();
      } else if (ch == '/') {
        _pos++;
        final right = _unary();
        if (right == 0) return 0; // Avoid division by zero
        left /= right;
      } else if (ch == '%') {
        _pos++;
        final right = _unary();
        if (right == 0) return 0; // Avoid modulo by zero
        left = left % right;
      } else {
        break;
      }
    }
    return left;
  }

  double _unary() {
    if (_pos < _input.length && _input[_pos] == '-') {
      _pos++;
      return -_primary();
    }
    return _primary();
  }

  double _primary() {
    _skipSpaces();
    if (_pos >= _input.length) return 0;

    final ch = _input[_pos];

    // Parenthesized expression
    if (ch == '(') {
      _pos++; // skip '('
      final result = _addSub();
      if (_pos < _input.length && _input[_pos] == ')') {
        _pos++; // skip ')'
      }
      return result;
    }

    // Variable (A-D mapped to byte values)
    final varValue = _tryVariable(ch);
    if (varValue != null) {
      _pos++;
      return varValue;
    }

    // Number (integer or decimal)
    return _parseNumber();
  }

  /// Attempts to resolve a single-character variable (A–D).
  /// Returns null if [ch] is not a known variable.
  double? _tryVariable(String ch) {
    switch (ch.toUpperCase()) {
      case 'A':
        return _a;
      case 'B':
        return _b;
      case 'C':
        return _c;
      case 'D':
        return _d;
      default:
        return null;
    }
  }

  /// Parses a numeric literal (integer or decimal) at the current position.
  double _parseNumber() {
    final start = _pos;
    while (_pos < _input.length &&
        (_input[_pos].contains(RegExp(r'[0-9.]')))) {
      _pos++;
    }
    if (_pos > start) {
      return double.parse(_input.substring(start, _pos));
    }
    return 0;
  }

  void _skipSpaces() {
    while (_pos < _input.length && _input[_pos] == ' ') {
      _pos++;
    }
  }
}
