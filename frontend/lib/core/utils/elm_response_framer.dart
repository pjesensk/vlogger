/// ELM327 response framing and cleanup shared by every adapter transport.
///
/// Both the BLE datasource and the TCP datasource (physical adapter or SimHub
/// simulator) feed raw text chunks into [ElmResponseFramer.add]. Responses end at
/// the `>` prompt; echoed commands, `SEARCHING...` banners and a trailing
/// `STOPPED` are removed so the repository sees one clean response per command.
///
/// Implements: FR-PROD-009 (one acquisition path for physical and simulated adapters)
library;

/// Accumulates adapter output and emits one cleaned response per `>` prompt.
class ElmResponseFramer {
  /// The ELM327 prompt character that signals end of response.
  static const String promptChar = '>';

  final StringBuffer _buffer = StringBuffer();

  /// Adds a raw [chunk] and returns every response completed by it.
  ///
  /// Text after the last prompt stays buffered until a later chunk completes it.
  List<String> add(String chunk) {
    _buffer.write(chunk);
    final current = _buffer.toString();
    final lastPrompt = current.lastIndexOf(promptChar);
    if (lastPrompt < 0) return const [];

    _buffer.clear();
    final remainder = current.substring(lastPrompt + 1);
    if (remainder.isNotEmpty) _buffer.write(remainder);

    final responses = <String>[];
    for (final segment in current.substring(0, lastPrompt).split(promptChar)) {
      final raw = segment.trim();
      if (raw.isEmpty) continue;
      final cleaned = stripEcho(raw);
      if (cleaned.isNotEmpty) responses.add(cleaned);
    }
    return responses;
  }

  /// Drops any partially received response (call before sending a new command).
  void clear() => _buffer.clear();

  /// Strips echoed commands and trailing STOPPED/noise from a response.
  ///
  /// Adapters can produce responses like:
  /// - `410C0000\rSTOPPED` — valid data + STOPPED (adapter was interrupted)
  /// - `0105\r41 05 7A` — echoed command + valid data
  /// - `SEARCHING...\r41 0C 0B F4` — first answer after protocol auto-detect
  /// - `STOPPED` — pure STOPPED (no valid data)
  ///
  /// Strategy: return the FIRST line that looks like OBD data (mode 41..4F or
  /// 6x) or a known ELM327 status answer (OK, NO DATA, ...).
  static String stripEcho(String response) {
    final lines = response
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) return response;
    if (lines.length == 1) return lines.first;

    for (final line in lines) {
      final upper = line.replaceAll(' ', '').toUpperCase();

      // Mode 01 (41), 03 (43), 09 (49), 22 (62) ... responses.
      if (RegExp(r'^4[1-9A-F][0-9A-F]+$').hasMatch(upper) ||
          RegExp(r'^6[0-9A-F][0-9A-F]+$').hasMatch(upper)) {
        return line;
      }

      // Known status responses that ARE the actual answer.
      if (upper == 'OK' ||
          upper == 'NODATA' ||
          upper == 'UNABLETOCONNECT' ||
          upper.startsWith('ELM327') ||
          upper == '?') {
        return line;
      }
    }

    // No valid OBD data: return the first line that is not an echo or STOPPED.
    for (final line in lines) {
      final upper = line.replaceAll(' ', '').toUpperCase();
      if (upper != 'STOPPED' &&
          !RegExp(r'^[0-9A-F]{4,8}$').hasMatch(upper) &&
          !upper.startsWith('AT')) {
        return line;
      }
    }

    return lines.first;
  }
}
