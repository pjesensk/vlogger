/// Tests for DtcDatabase — DTC code lookup and subsystem classification.
///
/// Covers: dtc_database.dart (getDescription, getSubsystem)
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/constants/dtc_database.dart';

void main() {
  group('DtcDatabase.getDescription', () {
    test('returns description for known code P0300', () {
      final desc = DtcDatabase.getDescription('P0300');
      expect(desc, isNotNull);
      expect(desc, contains('Misfire'));
    });

    test('returns description for known code P0171', () {
      final desc = DtcDatabase.getDescription('P0171');
      expect(desc, isNotNull);
      expect(desc, contains('Lean'));
    });

    test('handles lowercase input', () {
      final desc = DtcDatabase.getDescription('p0300');
      expect(desc, isNotNull);
    });

    test('returns null for unknown code', () {
      expect(DtcDatabase.getDescription('P9999'), isNull);
    });

    test('returns null for empty string', () {
      expect(DtcDatabase.getDescription(''), isNull);
    });

    test('returns description for P0217 (Engine Overtemp)', () {
      final desc = DtcDatabase.getDescription('P0217');
      expect(desc, isNotNull);
    });

    test('returns description for P0562 (System Voltage Low)', () {
      final desc = DtcDatabase.getDescription('P0562');
      expect(desc, isNotNull);
    });
  });

  group('DtcDatabase.getSubsystem', () {
    test('returns Fuel and Air Metering for P01xx', () {
      expect(DtcDatabase.getSubsystem('P0171'), 'Fuel and Air Metering');
    });

    test('returns Fuel and Air Metering (Injector) for P02xx', () {
      expect(
        DtcDatabase.getSubsystem('P0201'),
        'Fuel and Air Metering (Injector)',
      );
    });

    test('returns Ignition System / Misfire for P03xx', () {
      expect(DtcDatabase.getSubsystem('P0300'), 'Ignition System / Misfire');
    });

    test('returns Auxiliary Emission Controls for P04xx', () {
      expect(DtcDatabase.getSubsystem('P0420'), 'Auxiliary Emission Controls');
    });

    test('returns Vehicle Speed / Idle Control for P05xx', () {
      expect(DtcDatabase.getSubsystem('P0562'), 'Vehicle Speed / Idle Control');
    });

    test('returns Computer / Output Circuit for P06xx', () {
      expect(DtcDatabase.getSubsystem('P0600'), 'Computer / Output Circuit');
    });

    test('returns Transmission for P07xx', () {
      expect(DtcDatabase.getSubsystem('P0700'), 'Transmission');
    });

    test('returns null for non-P0 codes', () {
      expect(DtcDatabase.getSubsystem('B0100'), isNull);
      expect(DtcDatabase.getSubsystem('U0100'), isNull);
    });

    test('returns null for short codes', () {
      expect(DtcDatabase.getSubsystem('P0'), isNull);
      expect(DtcDatabase.getSubsystem('P'), isNull);
      expect(DtcDatabase.getSubsystem(''), isNull);
    });

    test('returns null for P00xx (unknown digit 0)', () {
      expect(DtcDatabase.getSubsystem('P0012'), isNull);
    });
  });
}
