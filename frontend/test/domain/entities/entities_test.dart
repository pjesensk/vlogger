import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/domain/entities/dtc.dart';
import 'package:vlogger_app/domain/entities/logging_session.dart';
import 'package:vlogger_app/domain/entities/telemetry_reading.dart';
import 'package:vlogger_app/domain/entities/vehicle_profile.dart';

void main() {
  group('Dtc', () {
    test('equality based on code and status', () {
      const dtc1 = Dtc(code: 'P0133', category: DtcCategory.powertrain);
      const dtc2 = Dtc(
        code: 'P0133',
        category: DtcCategory.powertrain,
        description: 'Different desc',
      );
      const dtc3 = Dtc(
        code: 'P0133',
        category: DtcCategory.powertrain,
        status: DtcStatus.pending,
      );

      expect(dtc1, equals(dtc2)); // same code+status
      expect(dtc1, isNot(equals(dtc3))); // different status
    });

    test('hashCode consistent with equality', () {
      const dtc1 = Dtc(code: 'P0420', category: DtcCategory.powertrain);
      const dtc2 = Dtc(code: 'P0420', category: DtcCategory.powertrain);
      expect(dtc1.hashCode, equals(dtc2.hashCode));
    });

    test('toString with description', () {
      const dtc = Dtc(
        code: 'P0133',
        category: DtcCategory.powertrain,
        description: 'O2 Sensor Slow Response',
      );
      expect(dtc.toString(), 'P0133: O2 Sensor Slow Response');
    });

    test('toString without description', () {
      const dtc = Dtc(code: 'P0420', category: DtcCategory.powertrain);
      expect(dtc.toString(), 'P0420');
    });

    test('DtcCategory values have correct prefix and displayName', () {
      expect(DtcCategory.powertrain.prefix, 'P');
      expect(DtcCategory.powertrain.displayName, 'Powertrain');
      expect(DtcCategory.body.prefix, 'B');
      expect(DtcCategory.body.displayName, 'Body');
      expect(DtcCategory.chassis.prefix, 'C');
      expect(DtcCategory.chassis.displayName, 'Chassis');
      expect(DtcCategory.network.prefix, 'U');
      expect(DtcCategory.network.displayName, 'Network');
    });

    test('DtcEvent stores timestamp, type, and dtcs', () {
      final now = DateTime.now();
      const dtc = Dtc(code: 'P0133', category: DtcCategory.powertrain);
      final event = DtcEvent(
        timestamp: now,
        type: DtcEventType.read,
        dtcs: [dtc],
      );

      expect(event.timestamp, now);
      expect(event.type, DtcEventType.read);
      expect(event.dtcs.length, 1);
      expect(event.dtcs.first.code, 'P0133');
    });

    test('DtcEvent with cleared type has empty dtcs', () {
      final event = DtcEvent(
        timestamp: DateTime.now(),
        type: DtcEventType.cleared,
      );
      expect(event.dtcs, isEmpty);
    });
  });

  group('LoggingSession', () {
    test('duration calculates difference between start and end', () {
      final session = LoggingSession(
        vehicleName: 'bmw_m140i',
        startTime: DateTime(2026, 7, 9, 10, 0),
        endTime: DateTime(2026, 7, 9, 10, 30),
        frequencyHz: 5,
        pidCodes: '0C,0D',
      );
      expect(session.duration, const Duration(minutes: 30));
    });

    test('durationFormatted shows hours and minutes', () {
      final session = LoggingSession(
        vehicleName: 'bmw_m140i',
        startTime: DateTime(2026, 7, 9, 10, 0),
        endTime: DateTime(2026, 7, 9, 11, 15),
        frequencyHz: 5,
        pidCodes: '0C,0D',
      );
      expect(session.durationFormatted, '1h 15m');
    });

    test('durationFormatted shows minutes and seconds', () {
      final session = LoggingSession(
        vehicleName: 'test',
        startTime: DateTime(2026, 7, 9, 10, 0, 0),
        endTime: DateTime(2026, 7, 9, 10, 5, 30),
        frequencyHz: 5,
        pidCodes: '0C',
      );
      expect(session.durationFormatted, '5m 30s');
    });

    test('durationFormatted shows seconds only', () {
      final session = LoggingSession(
        vehicleName: 'test',
        startTime: DateTime(2026, 7, 9, 10, 0, 0),
        endTime: DateTime(2026, 7, 9, 10, 0, 45),
        frequencyHz: 5,
        pidCodes: '0C',
      );
      expect(session.durationFormatted, '45s');
    });

    test('copyWith creates new instance with updated fields', () {
      final session = LoggingSession(
        id: 1,
        vehicleName: 'bmw_m140i',
        startTime: DateTime(2026, 7, 9, 10, 0),
        frequencyHz: 5,
        pidCodes: '0C,0D',
        readingCount: 0,
      );

      final updated = session.copyWith(
        status: SessionStatus.stopped,
        endTime: DateTime(2026, 7, 9, 10, 30),
        readingCount: 100,
        notes: 'Test trip',
      );

      expect(updated.id, 1);
      expect(updated.vehicleName, 'bmw_m140i');
      expect(updated.status, SessionStatus.stopped);
      expect(updated.readingCount, 100);
      expect(updated.notes, 'Test trip');
      expect(updated.endTime, DateTime(2026, 7, 9, 10, 30));
    });

    test('toString contains key information', () {
      final session = LoggingSession(
        vehicleName: 'lada_niva',
        startTime: DateTime(2026, 7, 9, 10, 0),
        endTime: DateTime(2026, 7, 9, 10, 5),
        frequencyHz: 5,
        pidCodes: '0C',
        readingCount: 50,
      );
      final str = session.toString();
      expect(str, contains('lada_niva'));
      expect(str, contains('50 readings'));
    });

    test('SessionStatus enum has all expected values', () {
      expect(SessionStatus.values.length, 4);
      expect(SessionStatus.values, contains(SessionStatus.active));
      expect(SessionStatus.values, contains(SessionStatus.stopped));
      expect(SessionStatus.values, contains(SessionStatus.interrupted));
      expect(SessionStatus.values, contains(SessionStatus.uploaded));
    });
  });

  group('TelemetryReading', () {
    test('constructor stores all fields', () {
      final now = DateTime.now();
      final reading = TelemetryReading(
        sessionId: 1,
        pidCode: '0C',
        pidName: 'engine_rpm',
        value: 2450.0,
        unit: 'rpm',
        timestamp: now,
        rawHex: '41 0C 09 92',
      );

      expect(reading.sessionId, 1);
      expect(reading.pidCode, '0C');
      expect(reading.pidName, 'engine_rpm');
      expect(reading.value, 2450.0);
      expect(reading.unit, 'rpm');
      expect(reading.timestamp, now);
      expect(reading.rawHex, '41 0C 09 92');
      expect(reading.id, isNull);
    });

    test('toString contains key information', () {
      final reading = TelemetryReading(
        sessionId: 1,
        pidCode: '0D',
        pidName: 'vehicle_speed',
        value: 120.0,
        unit: 'km/h',
        timestamp: DateTime(2026, 7, 9, 10, 0),
      );
      final str = reading.toString();
      expect(str, contains('vehicle_speed'));
      expect(str, contains('120.00'));
      expect(str, contains('km/h'));
    });
  });

  group('VehicleProfile', () {
    test('constructor stores all fields correctly', () {
      final profile = VehicleProfile(
        name: 'BMW M140i',
        year: 2018,
        protocol: 'auto',
        standardPids: [
          const PidDefinition(
            pid: '0C',
            name: 'Engine RPM',
            unit: 'rpm',
            formula: '(A*256+B)/4',
            min: 0,
            max: 16383,
          ),
        ],
        extendedPids: [],
        logging: const LoggingConfig(
          defaultFrequencyHz: 5,
          maxFrequencyHz: 10,
        ),
      );

      expect(profile.name, 'BMW M140i');
      expect(profile.year, 2018);
      expect(profile.protocol, 'auto');
      expect(profile.standardPids.length, 1);
      expect(profile.standardPids.first.pid, '0C');
      expect(profile.extendedPids, isEmpty);
      expect(profile.logging.defaultFrequencyHz, 5);
      expect(profile.logging.maxFrequencyHz, 10);
    });

    test('PidDefinition stores all fields', () {
      const pid = PidDefinition(
        pid: '0D',
        name: 'Vehicle Speed',
        unit: 'km/h',
        formula: 'A',
        min: 0,
        max: 255,
      );

      expect(pid.pid, '0D');
      expect(pid.name, 'Vehicle Speed');
      expect(pid.unit, 'km/h');
      expect(pid.formula, 'A');
      expect(pid.min, 0);
      expect(pid.max, 255);
    });
  });
}
