import '../../domain/entities/dtc.dart';
import '../constants/dtc_database.dart';
import 'elm327_parser.dart';

/// Parser for OBD-II DTC (Diagnostic Trouble Code) responses.
///
/// Handles Mode 03 (stored DTCs) and Mode 07 (pending DTCs) responses.
///
/// OBD-II DTC response format on ISO 15765-4 CAN (spaces off via ATS0):
/// - Mode 03 response prefix: "43"
/// - Mode 07 response prefix: "47"
/// - Next byte: number of DTCs reported by that ECU
/// - Each DTC is encoded in 2 bytes (4 hex chars)
/// - The first 2 bits of byte 1 encode the category (P/B/C/U)
/// - Remaining 14 bits encode the fault number
///
/// Example:
///   Response: "43010133" (Mode 03, count 1, 1 DTC)
///   Byte pair: 0x01 0x33
///   First 2 bits of 0x01 = 00 → P (Powertrain)
///   Remaining: 0133 → P0133
///
/// Verifies: FR-201, FR-202, FR-203, FR-204
class DtcParser {
  DtcParser._();

  /// Response mode prefix for stored DTCs (Mode 03 → response 43).
  static const String _storedDtcResponsePrefix = '43';

  /// Response mode prefix for pending DTCs (Mode 07 → response 47).
  static const String _pendingDtcResponsePrefix = '47';

  /// Response prefix for clear DTCs confirmation (Mode 04 → response 44).
  static const String clearDtcResponsePrefix = '44';

  /// Parses a Mode 03 response into a list of stored DTCs.
  ///
  /// [response] - Raw ELM327 response string (spaces already stripped via ATS0).
  ///
  /// Returns list of [Dtc] objects with status [DtcStatus.stored].
  /// Returns empty list if response is "NO DATA" or contains no valid DTCs.
  static List<Dtc> parseStoredDtcs(String response) {
    return _parseDtcResponse(
      response,
      _storedDtcResponsePrefix,
      DtcStatus.stored,
    );
  }

  /// Parses a Mode 07 response into a list of pending DTCs.
  ///
  /// [response] - Raw ELM327 response string.
  ///
  /// Returns list of [Dtc] objects with status [DtcStatus.pending].
  /// Returns empty list if response is "NO DATA" or contains no valid DTCs.
  static List<Dtc> parsePendingDtcs(String response) {
    return _parseDtcResponse(
      response,
      _pendingDtcResponsePrefix,
      DtcStatus.pending,
    );
  }

  /// Validates that a Mode 04 clear response is successful.
  ///
  /// Expected response: "44" (0x40 + Mode 04).
  /// Returns true if the clear was confirmed by the ECU.
  static bool isClearSuccessful(String response) {
    final cleaned = _cleanResponse(response);
    return cleaned.startsWith(clearDtcResponsePrefix);
  }

  /// Internal: Parse DTC response for both Mode 03 and Mode 07.
  static List<Dtc> _parseDtcResponse(
    String response,
    String expectedPrefix,
    DtcStatus status,
  ) {
    // Handle "NO DATA" — means no DTCs stored
    if (Elm327Parser.isNoData(response)) {
      return [];
    }

    // Handle error responses
    if (Elm327Parser.isError(response)) {
      return [];
    }

    // Handle multi-line responses (some ECUs split across lines)
    final lines = Elm327Parser.splitLines(response);
    final dtcs = <Dtc>[];

    for (final line in lines) {
      final cleaned = _cleanResponse(line);

      // Skip lines that don't start with the expected prefix
      if (!cleaned.startsWith(expectedPrefix)) {
        continue;
      }

      dtcs.addAll(
        _parseDtcLine(cleaned.substring(expectedPrefix.length), status),
      );
    }

    return dtcs;
  }

  /// Parses one ECU response line after its mode prefix: `NN` + `NN` pairs.
  ///
  /// On ISO 15765-4 (CAN) the first data byte is the number of DTCs. It is
  /// not part of a DTC; reading it as one would shift every following pair.
  /// At most `NN` pairs are decoded, so trailing padding is ignored.
  static List<Dtc> _parseDtcLine(String data, DtcStatus status) {
    if (data.length < 2) return const [];
    final count = int.tryParse(data.substring(0, 2), radix: 16);
    if (count == null) return const [];

    final dtcs = <Dtc>[];
    final pairs = data.substring(2);
    for (int i = 0; dtcs.length < count && i + 3 < pairs.length; i += 4) {
      final dtc = _decodeDtcBytes(pairs.substring(i, i + 4), status);
      if (dtc != null) {
        dtcs.add(dtc);
      }
    }
    return dtcs;
  }

  /// Decodes 2 bytes (4 hex chars) into a DTC code.
  ///
  /// Byte encoding:
  /// ```
  /// Byte 1: [C1 C0 D3 D2 D1 D0 _ _] → actually:
  ///   Bits 7-6: Category (00=P, 01=C, 10=B, 11=U)
  ///   Bits 5-4: Second character digit
  ///   Bits 3-0: Third character digit
  /// Byte 2: [D3 D2 D1 D0 D3 D2 D1 D0]
  ///   Bits 7-4: Fourth character digit
  ///   Bits 3-0: Fifth character digit
  /// ```
  ///
  /// Example: 0x0133 → P0133
  ///   Byte 1 = 0x01 = 0000 0001
  ///     Bits 7-6 = 00 → P
  ///     Bits 5-4 = 00 → '0'
  ///     Bits 3-0 = 0001 → '1'
  ///   Byte 2 = 0x33 = 0011 0011
  ///     Bits 7-4 = 0011 → '3'
  ///     Bits 3-0 = 0011 → '3'
  ///   Result: P0133
  static Dtc? _decodeDtcBytes(String hexChars, DtcStatus status) {
    if (hexChars.length != 4) return null;

    // Parse the two bytes
    final byte1 = int.tryParse(hexChars.substring(0, 2), radix: 16);
    final byte2 = int.tryParse(hexChars.substring(2, 4), radix: 16);

    if (byte1 == null || byte2 == null) return null;

    // 0x0000 means no DTC (padding)
    if (byte1 == 0 && byte2 == 0) return null;

    // Extract category from bits 7-6 of byte 1
    final categoryBits = (byte1 >> 6) & 0x03;
    final category = _categoryFromBits(categoryBits);

    // Extract the 4 code digits
    final digit2 = (byte1 >> 4) & 0x03; // bits 5-4
    final digit3 = byte1 & 0x0F; // bits 3-0
    final digit4 = (byte2 >> 4) & 0x0F; // bits 7-4 of byte 2
    final digit5 = byte2 & 0x0F; // bits 3-0 of byte 2

    // Build the DTC code string
    final code =
        '${category.prefix}$digit2${digit3.toRadixString(16).toUpperCase()}${digit4.toRadixString(16).toUpperCase()}${digit5.toRadixString(16).toUpperCase()}';

    // Look up description
    final description = DtcDatabase.getDescription(code);

    return Dtc(
      code: code,
      description: description,
      category: category,
      status: status,
    );
  }

  /// Maps the 2-bit category value to [DtcCategory].
  ///
  /// Encoding per SAE J2012:
  /// - 00 = P (Powertrain)
  /// - 01 = C (Chassis)
  /// - 10 = B (Body)
  /// - 11 = U (Network/Undefined)
  static DtcCategory _categoryFromBits(int bits) {
    return switch (bits) {
      0x00 => DtcCategory.powertrain,
      0x01 => DtcCategory.chassis,
      0x02 => DtcCategory.body,
      0x03 => DtcCategory.network,
      _ => DtcCategory.powertrain, // fallback, should never happen
    };
  }

  /// Cleans the response string by removing whitespace and control chars.
  static String _cleanResponse(String response) {
    return response
        .replaceAll(' ', '')
        .replaceAll('\r', '')
        .replaceAll('\n', '')
        .replaceAll('>', '')
        .trim()
        .toUpperCase();
  }
}
