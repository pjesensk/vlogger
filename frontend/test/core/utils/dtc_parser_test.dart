import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/dtc_parser.dart';
import 'package:vlogger_app/domain/entities/dtc.dart';

void main() {
  group('DtcParser.parseStoredDtcs', () {
    test('parses single DTC from Mode 03 response', () {
      // 0x01 0x33 → P0133 (O2 Sensor Circuit Slow Response)
      const response = '430133000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P0133');
      expect(dtcs[0].category, DtcCategory.powertrain);
      expect(dtcs[0].status, DtcStatus.stored);
      expect(dtcs[0].description, isNotNull);
      expect(dtcs[0].description, contains('O2 Sensor'));
    });

    test('parses multiple DTCs from single response', () {
      // P0133 + P0420 (Catalyst Efficiency Below Threshold)
      // P0420: 0x04 0x20
      const response = '430133042000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 2);
      expect(dtcs[0].code, 'P0133');
      expect(dtcs[1].code, 'P0420');
      expect(dtcs[1].description, contains('Catalyst'));
    });

    test('parses three DTCs padded in 6-byte response', () {
      // P0300 (0x0300) + P0171 (0x0171) + P0507 (0x0507)
      const response = '430300017105070000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      // Should get 3 DTCs (last 0000 is padding, filtered out)
      expect(dtcs.length, 3);
      expect(dtcs[0].code, 'P0300');
      expect(dtcs[1].code, 'P0171');
      expect(dtcs[2].code, 'P0507');
    });

    test('returns empty list for NO DATA response', () {
      const response = 'NO DATA';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs, isEmpty);
    });

    test('returns empty list for error response', () {
      const response = 'UNABLE TO CONNECT';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs, isEmpty);
    });

    test('returns empty list for unknown command response', () {
      const response = '?';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs, isEmpty);
    });

    test('filters out zero-padding bytes (0000)', () {
      // Single DTC with zero-padding
      const response = '430133000000000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P0133');
    });

    test('handles response with spaces', () {
      const response = '43 01 33 00 00 00';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P0133');
    });

    test('handles response with prompt character', () {
      const response = '430133000000>';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P0133');
    });

    test('parses Chassis category DTC (C0xxx)', () {
      // C0035: category bits = 01, sub = 00, remaining = 0x35
      // Byte1 = 0100 0000 = 0x40, Byte2 = 0x35
      const response = '434035000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'C0035');
      expect(dtcs[0].category, DtcCategory.chassis);
    });

    test('parses Body category DTC (B0xxx)', () {
      // B0100: category bits = 10, sub = 00, digit3 = 1, byte2 = 0x00
      // Byte1 = 1000 0001 = 0x81, Byte2 = 0x00
      const response = '438100000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'B0100');
      expect(dtcs[0].category, DtcCategory.body);
    });

    test('parses Network category DTC (U0xxx)', () {
      // U0100: category bits = 11, sub = 00, digit3 = 1, byte2 = 0x00
      // Byte1 = 1100 0001 = 0xC1, Byte2 = 0x00
      const response = '43C100000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'U0100');
      expect(dtcs[0].category, DtcCategory.network);
    });

    test('handles multi-line response', () {
      // Some ECUs split DTCs across multiple lines
      const response = '430133\r\n430420';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 2);
      expect(dtcs[0].code, 'P0133');
      expect(dtcs[1].code, 'P0420');
    });

    test('returns null description for unknown DTC code', () {
      // P0999 — not in our database
      // Byte1 = 0000 1001 = 0x09, Byte2 = 0x99
      const response = '430999000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P0999');
      expect(dtcs[0].description, isNull);
    });
  });

  group('DtcParser.parsePendingDtcs', () {
    test('parses pending DTC from Mode 07 response', () {
      // Mode 07 response prefix is "47"
      const response = '470133000000';
      final dtcs = DtcParser.parsePendingDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P0133');
      expect(dtcs[0].status, DtcStatus.pending);
    });

    test('returns empty list for NO DATA response', () {
      const response = 'NO DATA';
      final dtcs = DtcParser.parsePendingDtcs(response);

      expect(dtcs, isEmpty);
    });

    test('ignores Mode 03 prefix in Mode 07 response', () {
      // Should not parse "43..." lines when expecting "47..."
      const response = '430133000000';
      final dtcs = DtcParser.parsePendingDtcs(response);

      expect(dtcs, isEmpty);
    });
  });

  group('DtcParser.isClearSuccessful', () {
    test('returns true for valid Mode 04 response', () {
      expect(DtcParser.isClearSuccessful('44'), isTrue);
    });

    test('returns true for response with trailing data', () {
      expect(DtcParser.isClearSuccessful('44\r\n>'), isTrue);
    });

    test('returns false for NO DATA', () {
      expect(DtcParser.isClearSuccessful('NO DATA'), isFalse);
    });

    test('returns false for error response', () {
      expect(DtcParser.isClearSuccessful('?'), isFalse);
    });

    test('returns false for wrong mode response', () {
      expect(DtcParser.isClearSuccessful('43'), isFalse);
    });
  });

  group('DTC byte encoding edge cases', () {
    test('parses P1xxx (manufacturer specific, sub=1)', () {
      // P1234: category=00(P), sub=01, digit3=2, byte2=0x34
      // Byte1 = 0001 0010 = 0x12, Byte2 = 0x34
      const response = '431234000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P1234');
      expect(dtcs[0].category, DtcCategory.powertrain);
    });

    test('parses P2xxx (sub=2)', () {
      // P2000: category=00(P), sub=10, digit3=0, byte2=0x00
      // Byte1 = 0010 0000 = 0x20, Byte2 = 0x00
      const response = '432000000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P2000');
      expect(dtcs[0].category, DtcCategory.powertrain);
    });

    test('parses P3xxx (sub=3)', () {
      // P3000: category=00(P), sub=11, digit3=0, byte2=0x00
      // Byte1 = 0011 0000 = 0x30, Byte2 = 0x00
      const response = '433000000000';
      final dtcs = DtcParser.parseStoredDtcs(response);

      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P3000');
      expect(dtcs[0].category, DtcCategory.powertrain);
    });

    test('handles lowercase hex in response', () {
      const response = '430133000000';
      final dtcsLower = DtcParser.parseStoredDtcs(response.toLowerCase());

      expect(dtcsLower.length, 1);
      expect(dtcsLower[0].code, 'P0133');
    });
  });
}
