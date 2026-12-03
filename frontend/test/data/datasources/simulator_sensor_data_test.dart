/// Tests for SimulatorSensorData mixin — verifies sensor simulation across
/// all trip phases for BMW, Lada, and Lacetti profiles.
///
/// Covers: simulator_sensor_data.dart
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/data/datasources/simulator_sensor_data.dart';

/// Test implementation of the SimulatorSensorData mixin.
class _TestSensorData with SimulatorSensorData {
  @override
  final SimulatedVehicleType vehicleType;

  @override
  int currentPhase;

  @override
  final Random rng;

  _TestSensorData({
    required this.vehicleType,
  })  : currentPhase = 0,
        rng = Random(42);
}

void main() {
  group('SimulatorSensorData — BMW profile', () {
    late _TestSensorData sensor;

    setUp(() {
      sensor = _TestSensorData(vehicleType: SimulatedVehicleType.bmw);
    });

    test('isBmwProfile returns true for BMW', () {
      expect(sensor.isBmwProfile, true);
    });

    test('simulateRpm returns realistic values for all phases', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        final rpm = sensor.simulateRpm();
        expect(rpm, greaterThan(0), reason: 'Phase $phase');
        expect(rpm, lessThan(6000), reason: 'Phase $phase');
      }
      // Default case (phase > 4)
      sensor.currentPhase = 5;
      expect(sensor.simulateRpm(), greaterThan(0));
    });

    test('simulateSpeed returns 0 at cold start, high on highway', () {
      sensor.currentPhase = 0;
      expect(sensor.simulateSpeed(), equals(0));
      sensor.currentPhase = 3; // highway
      expect(sensor.simulateSpeed(), greaterThan(100));
    });

    test('simulateCoolantTemp increases through phases', () {
      sensor.currentPhase = 0;
      final cold = sensor.simulateCoolantTemp();
      sensor.currentPhase = 3;
      final hot = sensor.simulateCoolantTemp();
      expect(hot, greaterThan(cold));
    });

    test('simulateThrottle returns 0 at cold start', () {
      sensor.currentPhase = 0;
      expect(sensor.simulateThrottle(), equals(0));
      sensor.currentPhase = 3;
      expect(sensor.simulateThrottle(), greaterThan(50));
    });

    test('simulateIntakePressure peaks at highway (boost)', () {
      sensor.currentPhase = 3;
      expect(sensor.simulateIntakePressure(), greaterThan(150));
    });

    test('simulateIntakeTemp reasonable range', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        final temp = sensor.simulateIntakeTemp();
        expect(temp, greaterThan(10));
        expect(temp, lessThan(60));
      }
      // Default case
      sensor.currentPhase = 9;
      expect(sensor.simulateIntakeTemp(), closeTo(22, 5));
    });

    test('simulateMaf returns values for all phases', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        final maf = sensor.simulateMaf();
        expect(maf, greaterThan(0));
      }
      // Default case
      sensor.currentPhase = 7;
      expect(sensor.simulateMaf(), closeTo(2.5, 1));
    });

    test('simulateVoltage drops in anomaly phase (4)', () {
      sensor.currentPhase = 2;
      final normal = sensor.simulateVoltage();
      sensor.currentPhase = 4;
      final anomaly = sensor.simulateVoltage();
      expect(anomaly, lessThan(normal));
      expect(anomaly, lessThan(12)); // Voltage drop!
    });

    test('simulateEngineLoad increases through phases', () {
      sensor.currentPhase = 0;
      final idle = sensor.simulateEngineLoad();
      sensor.currentPhase = 3;
      final load = sensor.simulateEngineLoad();
      expect(load, greaterThan(idle));
    });

    test('default cases (phase > 4) return base values', () {
      sensor.currentPhase = 8;
      expect(sensor.simulateSpeed(), equals(0));
      expect(sensor.simulateThrottle(), equals(0));
      expect(sensor.simulateIntakePressure(), closeTo(33, 5));
      expect(sensor.simulateVoltage(), closeTo(14.1, 0.5));
      expect(sensor.simulateEngineLoad(), closeTo(15, 5));
      expect(sensor.simulateCoolantTemp(), equals(25));
    });

    test('simulateShortTermFuelTrim returns small values for BMW', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        final stft = sensor.simulateShortTermFuelTrim();
        expect(stft, greaterThan(-15));
        expect(stft, lessThan(15));
      }
    });

    test('simulateLongTermFuelTrim stays near zero for BMW', () {
      sensor.currentPhase = 2;
      final ltft = sensor.simulateLongTermFuelTrim();
      expect(ltft, closeTo(1, 3));
    });

    test('simulateO2SensorB1S1 oscillates for BMW', () {
      final voltage = sensor.simulateO2SensorB1S1();
      expect(voltage, greaterThan(0));
      expect(voltage, lessThan(1.0));
    });
  });

  group('SimulatorSensorData — Lada profile', () {
    late _TestSensorData sensor;

    setUp(() {
      sensor = _TestSensorData(vehicleType: SimulatedVehicleType.lada);
    });

    test('isBmwProfile returns false for Lada', () {
      expect(sensor.isBmwProfile, false);
    });

    test('simulateRpm returns realistic Lada values', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        final rpm = sensor.simulateRpm();
        expect(rpm, greaterThan(0), reason: 'Phase $phase');
        expect(rpm, lessThan(5000), reason: 'Phase $phase');
      }
      sensor.currentPhase = 6;
      expect(sensor.simulateRpm(), greaterThan(0));
    });

    test('simulateSpeed varies by phase', () {
      sensor.currentPhase = 0;
      expect(sensor.simulateSpeed(), equals(0));
      sensor.currentPhase = 1; // village
      expect(sensor.simulateSpeed(), greaterThan(20));
    });

    test('simulateCoolantTemp overheats on hill climb (phase 3)', () {
      sensor.currentPhase = 3;
      expect(sensor.simulateCoolantTemp(), greaterThan(95));
    });

    test('simulateThrottle at max on hill climb', () {
      sensor.currentPhase = 3;
      expect(sensor.simulateThrottle(), greaterThan(60));
    });

    test('simulateIntakePressure (NA engine — no boost)', () {
      sensor.currentPhase = 3;
      expect(sensor.simulateIntakePressure(), lessThan(100));
    });

    test('simulateIntakeTemp reasonable for all phases', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        expect(sensor.simulateIntakeTemp(), greaterThan(5));
        expect(sensor.simulateIntakeTemp(), lessThan(50));
      }
      sensor.currentPhase = 9;
      expect(sensor.simulateIntakeTemp(), closeTo(15, 5));
    });

    test('simulateVoltage stays stable (no anomaly)', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        expect(sensor.simulateVoltage(), greaterThan(13));
        expect(sensor.simulateVoltage(), lessThan(15));
      }
      sensor.currentPhase = 7;
      expect(sensor.simulateVoltage(), closeTo(13.8, 0.5));
    });

    test('simulateEngineLoad peaks on hill climb (phase 3)', () {
      sensor.currentPhase = 3;
      expect(sensor.simulateEngineLoad(), greaterThan(80));
    });

    test('default cases (phase > 4) return Lada base values', () {
      sensor.currentPhase = 8;
      expect(sensor.simulateSpeed(), equals(0));
      expect(sensor.simulateThrottle(), equals(0));
      expect(sensor.simulateIntakePressure(), closeTo(30, 5));
      expect(sensor.simulateVoltage(), closeTo(13.8, 0.5));
      expect(sensor.simulateEngineLoad(), closeTo(12, 5));
      expect(sensor.simulateCoolantTemp(), equals(18));
    });

    test('simulateLongTermFuelTrim slight positive for Lada', () {
      sensor.currentPhase = 2;
      final ltft = sensor.simulateLongTermFuelTrim();
      expect(ltft, closeTo(3, 4));
    });
  });

  group('SimulatorSensorData — Lacetti profile (idle instability)', () {
    late _TestSensorData sensor;

    setUp(() {
      sensor = _TestSensorData(vehicleType: SimulatedVehicleType.lacetti);
    });

    test('isBmwProfile returns false for Lacetti', () {
      expect(sensor.isBmwProfile, false);
    });

    test('simulateRpm shows high idle at cold start (phase 0)', () {
      sensor.currentPhase = 0;
      final rpm = sensor.simulateRpm();
      expect(rpm, greaterThan(1050));
      expect(rpm, lessThan(1200));
    });

    test('simulateRpm shows normal idle when warm (phase 1)', () {
      sensor.currentPhase = 1;
      final rpm = sensor.simulateRpm();
      expect(rpm, greaterThan(800));
      expect(rpm, lessThan(900));
    });

    test('simulateRpm shows rough idle hunting (phase 2)', () {
      sensor.currentPhase = 2;
      // With ±150 noise around 750, we can get 600-900
      final rpm = sensor.simulateRpm();
      expect(rpm, greaterThan(500));
      expect(rpm, lessThan(1000));
    });

    test('simulateRpm shows stall risk — very low (phase 3)', () {
      sensor.currentPhase = 3;
      final rpm = sensor.simulateRpm();
      expect(rpm, greaterThan(300));
      expect(rpm, lessThan(700));
    });

    test('simulateRpm recovery (phase 4)', () {
      sensor.currentPhase = 4;
      final rpm = sensor.simulateRpm();
      expect(rpm, greaterThan(750));
      expect(rpm, lessThan(900));
    });

    test('simulateSpeed always 0 (idle troubleshooting, stationary)', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        expect(sensor.simulateSpeed(), equals(0));
      }
    });

    test('simulateCoolantTemp warms up normally (no overheat)', () {
      sensor.currentPhase = 0;
      final cold = sensor.simulateCoolantTemp();
      expect(cold, lessThan(30));
      sensor.currentPhase = 3;
      final warm = sensor.simulateCoolantTemp();
      expect(warm, greaterThan(85));
      expect(warm, lessThan(100)); // No overheating
    });

    test('simulateThrottle near 0 at idle', () {
      sensor.currentPhase = 1; // Warm idle
      expect(sensor.simulateThrottle(), equals(0));
      sensor.currentPhase = 3; // Stall risk
      expect(sensor.simulateThrottle(), equals(0));
    });

    test('simulateIntakePressure fluctuates during rough idle (phase 2)',
        () {
      sensor.currentPhase = 1; // Normal warm idle
      final normal = sensor.simulateIntakePressure();
      expect(normal, closeTo(32, 5));

      sensor.currentPhase = 3; // Stall risk — high MAP (air leak)
      final high = sensor.simulateIntakePressure();
      expect(high, greaterThan(40));
    });

    test('simulateMaf drops during stall risk (phase 3)', () {
      sensor.currentPhase = 1; // Normal
      final normal = sensor.simulateMaf();
      expect(normal, closeTo(2.8, 0.5));

      sensor.currentPhase = 3; // Stall risk — low airflow
      final low = sensor.simulateMaf();
      expect(low, lessThan(2.5));
    });

    test('simulateShortTermFuelTrim elevated during rough idle', () {
      sensor.currentPhase = 1; // Normal
      final normal = sensor.simulateShortTermFuelTrim();
      expect(normal, closeTo(2, 5));

      sensor.currentPhase = 3; // Stall risk — high STFT (lean compensation)
      final high = sensor.simulateShortTermFuelTrim();
      expect(high, greaterThan(5));
    });

    test('simulateLongTermFuelTrim chronically elevated (all phases)', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        final ltft = sensor.simulateLongTermFuelTrim();
        expect(ltft, greaterThan(9),
            reason: 'Phase $phase should show chronic lean');
      }
    });

    test('simulateO2SensorB1S1 biased low during rough idle', () {
      sensor.currentPhase = 1; // Normal — should oscillate
      final normal = sensor.simulateO2SensorB1S1();
      expect(normal, greaterThan(0.05));
      expect(normal, lessThan(0.9));

      sensor.currentPhase = 3; // Stall risk — stuck low (lean)
      final low = sensor.simulateO2SensorB1S1();
      expect(low, lessThan(0.3));
    });

    test('simulateVoltage stable (no voltage issue for Lacetti)', () {
      for (var phase = 0; phase <= 4; phase++) {
        sensor.currentPhase = phase;
        final voltage = sensor.simulateVoltage();
        expect(voltage, greaterThan(13));
        expect(voltage, lessThan(15));
      }
    });

    test('simulateEngineLoad low during stall risk', () {
      sensor.currentPhase = 3;
      final load = sensor.simulateEngineLoad();
      expect(load, lessThan(20));
    });

    test('default cases (phase > 4) return Lacetti base values', () {
      sensor.currentPhase = 8;
      expect(sensor.simulateSpeed(), equals(0));
      expect(sensor.simulateThrottle(), equals(0));
      expect(sensor.simulateIntakePressure(), closeTo(32, 5));
      expect(sensor.simulateVoltage(), closeTo(14.0, 0.5));
      expect(sensor.simulateEngineLoad(), closeTo(15, 5));
      expect(sensor.simulateCoolantTemp(), equals(88));
      expect(sensor.simulateRpm(), closeTo(850, 30));
    });
  });
}
