/// Unit tests for PID response parser and formula evaluator.
///
/// Verifies: FR-301, FR-303-308 (PID parsing for all common vehicle data)
import 'package:flutter_test/flutter_test.dart';

import 'package:vlogger_app/core/utils/pid_parser.dart';
import 'package:vlogger_app/domain/entities/vehicle_profile.dart';

void main() {
  late PidParser parser;

  setUp(() {
    parser = PidParser();
  });

  group('PidParser.parse — Mode 01 response parsing', () {
    test('parses RPM correctly: ((A*256)+B)/4', () {
      // 0x1A = 26, 0xF8 = 248 → ((26*256)+248)/4 = 1726 RPM
      const pidDef = PidDefinition(
        pid: '0C',
        name: 'Engine RPM',
        unit: 'rpm',
        formula: '((A*256)+B)/4',
        min: 0,
        max: 7000,
      );

      final reading = parser.parse('410C1AF8', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(1726.0, 0.01));
      expect(reading.pid.name, 'Engine RPM');
    });

    test('parses vehicle speed correctly: A', () {
      // 0x50 = 80 → speed = 80 km/h
      const pidDef = PidDefinition(
        pid: '0D',
        name: 'Vehicle Speed',
        unit: 'km/h',
        formula: 'A',
        min: 0,
        max: 260,
      );

      final reading = parser.parse('410D50', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(80.0, 0.01));
    });

    test('parses coolant temperature correctly: A-40', () {
      // 0x5A = 90 → temp = 90 - 40 = 50°C
      const pidDef = PidDefinition(
        pid: '05',
        name: 'Coolant Temperature',
        unit: '°C',
        formula: 'A-40',
        min: -40,
        max: 215,
      );

      final reading = parser.parse('41055A', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(50.0, 0.01));
    });

    test('parses throttle position correctly: (A*100)/255', () {
      // 0x80 = 128 → (128*100)/255 ≈ 50.2%
      const pidDef = PidDefinition(
        pid: '11',
        name: 'Throttle Position',
        unit: '%',
        formula: '(A*100)/255',
        min: 0,
        max: 100,
      );

      final reading = parser.parse('411180', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(50.196, 0.01));
    });

    test('parses battery voltage correctly: ((A*256)+B)/1000', () {
      // 0x37 = 55, 0xDC = 220 → ((55*256)+220)/1000 = 14.3 V
      const pidDef = PidDefinition(
        pid: '42',
        name: 'Control Module Voltage',
        unit: 'V',
        formula: '((A*256)+B)/1000',
        min: 0,
        max: 16,
      );

      final reading = parser.parse('414237DC', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(14.3, 0.01));
    });

    test('parses intake manifold pressure correctly: A', () {
      // 0x65 = 101 → pressure = 101 kPa (atmospheric)
      const pidDef = PidDefinition(
        pid: '0B',
        name: 'Intake Manifold Pressure',
        unit: 'kPa',
        formula: 'A',
        min: 0,
        max: 255,
      );

      final reading = parser.parse('410B65', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(101.0, 0.01));
    });

    test('parses timing advance correctly: (A/2)-64', () {
      // 0x8C = 140 → (140/2)-64 = 6°
      const pidDef = PidDefinition(
        pid: '0E',
        name: 'Timing Advance',
        unit: '° before TDC',
        formula: '(A/2)-64',
        min: -64,
        max: 63.5,
      );

      final reading = parser.parse('410E8C', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(6.0, 0.01));
    });

    test('parses MAF air flow rate correctly: ((A*256)+B)/100', () {
      // 0x01 = 1, 0xF4 = 244 → ((1*256)+244)/100 = 5.0 g/s
      const pidDef = PidDefinition(
        pid: '10',
        name: 'MAF Air Flow Rate',
        unit: 'g/s',
        formula: '((A*256)+B)/100',
        min: 0,
        max: 655.35,
      );

      final reading = parser.parse('411001F4', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(5.0, 0.01));
    });

    test('parses engine load correctly: (A*100)/255', () {
      // 0xFF = 255 → (255*100)/255 = 100%
      const pidDef = PidDefinition(
        pid: '04',
        name: 'Calculated Engine Load',
        unit: '%',
        formula: '(A*100)/255',
        min: 0,
        max: 100,
      );

      final reading = parser.parse('4104FF', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(100.0, 0.01));
    });

    test('parses response with spaces', () {
      const pidDef = PidDefinition(
        pid: '0C',
        name: 'Engine RPM',
        unit: 'rpm',
        formula: '((A*256)+B)/4',
        min: 0,
        max: 7000,
      );

      // Spaces should be stripped
      final reading = parser.parse('41 0C 1A F8', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(1726.0, 0.01));
    });

    test('parses response with CR/LF and prompt', () {
      const pidDef = PidDefinition(
        pid: '0D',
        name: 'Vehicle Speed',
        unit: 'km/h',
        formula: 'A',
        min: 0,
        max: 260,
      );

      final reading = parser.parse('410D50\r\n>', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(80.0, 0.01));
    });
  });

  group('PidParser.parse — Extended PID (Mode 22)', () {
    test('parses extended boost pressure: ((A*256)+B)*0.1', () {
      // 0x07 = 7, 0xD0 = 208 → ((7*256)+208)*0.1 = 200.0 mbar
      const pidDef = PidDefinition(
        pid: '2C01',
        name: 'Boost Pressure Actual',
        unit: 'mbar',
        formula: '((A*256)+B)*0.1',
        min: 0,
        max: 3000,
      );

      final reading = parser.parse('622C0107D0', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(200.0, 0.01));
    });

    test('parses extended with offset: ((A*256)+B)*0.1-100', () {
      // 0x04 = 4, 0x4C = 76 → ((4*256)+76)*0.1-100 = 110.0 - 100 = 10.0°C
      const pidDef = PidDefinition(
        pid: '2C04',
        name: 'Charge Air Temperature',
        unit: '°C',
        formula: '((A*256)+B)*0.1-100',
        min: -40,
        max: 200,
      );

      final reading = parser.parse('622C04044C', pidDef);
      expect(reading, isNotNull);
      expect(reading!.value, closeTo(10.0, 0.1));
    });
  });

  group('PidParser.parse — Error handling', () {
    const pidDef = PidDefinition(
      pid: '0C',
      name: 'Engine RPM',
      unit: 'rpm',
      formula: '((A*256)+B)/4',
      min: 0,
      max: 7000,
    );

    test('returns null for NO DATA response', () {
      expect(parser.parse('NO DATA', pidDef), isNull);
    });

    test('returns null for NODATA response (no space)', () {
      expect(parser.parse('NODATA', pidDef), isNull);
    });

    test('returns null for ERROR response', () {
      expect(parser.parse('ERROR', pidDef), isNull);
    });

    test('returns null for empty response', () {
      expect(parser.parse('', pidDef), isNull);
    });

    test('returns null for ? response', () {
      expect(parser.parse('?', pidDef), isNull);
    });

    test('returns null for UNABLE TO CONNECT', () {
      expect(parser.parse('UNABLE TO CONNECT', pidDef), isNull);
    });

    test('returns null for SEARCHING...', () {
      expect(parser.parse('SEARCHING...', pidDef), isNull);
    });

    test('returns null for wrong PID in response', () {
      // Response is for PID 0D, but we asked for 0C
      expect(parser.parse('410D50', pidDef), isNull);
    });
  });

  group('PidParser.parseSupportedPids', () {
    test('parses PID 00 bitmask correctly', () {
      // Response format: "41" + PID "00" + 4 data bytes "BE1FA813"
      // BE1FA813 → binary:
      // B=1011, E=1110 → 10111110 → PIDs 01,03,04,05,06,07,08
      // 1=0001, F=1111 → 00011111 → PIDs 12,13,14,15,16
      // A=1010, 8=1000 → 10101000 → PIDs 17,19,21
      // 1=0001, 3=0011 → 00010011 → PIDs 28,31,32
      final supported = parser.parseSupportedPids('4100BE1FA813', '00');
      // This is a simplified test — just verify it returns a non-empty set
      // for a valid bitmask response
      expect(supported, isNotEmpty);
      // Verify specific PIDs based on the bitmask
      expect(supported.contains('01'), isTrue); // First bit of BE
      expect(supported.contains('0C'), isTrue); // PID 12 (RPM)
    });

    test('returns empty set for NO DATA', () {
      final supported = parser.parseSupportedPids('NO DATA', '00');
      expect(supported, isEmpty);
    });

    test('returns empty set for insufficient bytes', () {
      final supported = parser.parseSupportedPids('410001', '00');
      expect(supported, isEmpty);
    });
  });

  group('PidParser.evaluateFormula — Expression evaluator', () {
    test('evaluates single variable A', () {
      expect(PidParser.evaluateFormula('A', [100]), closeTo(100.0, 0.01));
    });

    test('evaluates A-40', () {
      expect(PidParser.evaluateFormula('A-40', [90]), closeTo(50.0, 0.01));
    });

    test('evaluates ((A*256)+B)/4', () {
      expect(
        PidParser.evaluateFormula('((A*256)+B)/4', [0x1A, 0xF8]),
        closeTo(1726.0, 0.01),
      );
    });

    test('evaluates (A*100)/255', () {
      expect(
        PidParser.evaluateFormula('(A*100)/255', [128]),
        closeTo(50.196, 0.01),
      );
    });

    test('evaluates ((A*256)+B)/1000', () {
      expect(
        PidParser.evaluateFormula('((A*256)+B)/1000', [0x37, 0xDC]),
        closeTo(14.3, 0.01),
      );
    });

    test('evaluates (A/2)-64', () {
      expect(
        PidParser.evaluateFormula('(A/2)-64', [140]),
        closeTo(6.0, 0.01),
      );
    });

    test('evaluates ((A*256)+B)*0.1', () {
      expect(
        PidParser.evaluateFormula('((A*256)+B)*0.1', [7, 208]),
        closeTo(200.0, 0.01),
      );
    });

    test('evaluates ((A*256)+B)*0.1-100', () {
      expect(
        PidParser.evaluateFormula('((A*256)+B)*0.1-100', [4, 76]),
        closeTo(10.0, 0.1),
      );
    });

    test('evaluates ((A*256)+B)/100', () {
      expect(
        PidParser.evaluateFormula('((A*256)+B)/100', [1, 244]),
        closeTo(5.0, 0.01),
      );
    });

    test('handles division by zero gracefully', () {
      expect(PidParser.evaluateFormula('A/0', [100]), closeTo(0.0, 0.01));
    });

    test('returns null for empty bytes', () {
      expect(PidParser.evaluateFormula('A', []), isNull);
    });

    test('handles missing bytes (B defaults to 0)', () {
      expect(
        PidParser.evaluateFormula('((A*256)+B)/4', [26]),
        closeTo(1664.0, 0.01), // ((26*256)+0)/4 = 1664
      );
    });
  });
}
