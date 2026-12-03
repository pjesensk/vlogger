import 'dart:math';

/// Enum representing the simulated vehicle type.
enum SimulatedVehicleType { bmw, lada, lacetti }

/// Mixin providing simulated sensor data for vehicle profiles.
///
/// Generates realistic telemetry values for each trip phase based on
/// the selected vehicle profile.
///
/// Trip phases:
/// - BMW:     0=cold start, 1=warm-up, 2=city, 3=highway, 4=voltage_anomaly
/// - Lada:    0=cold start, 1=village, 2=gravel, 3=hill_climb, 4=descent
/// - Lacetti: 0=cold start, 1=warm-up, 2=rough_idle, 3=stall_risk, 4=recovery
mixin SimulatorSensorData {
  /// The type of vehicle being simulated.
  SimulatedVehicleType get vehicleType;

  /// Whether the selected profile is a BMW-type vehicle.
  bool get isBmwProfile => vehicleType == SimulatedVehicleType.bmw;

  /// Current trip phase (0–4).
  int get currentPhase;

  /// Random number generator (seeded for reproducibility).
  Random get rng;

  // ---------------------------------------------------------------------------
  // Sensor simulation methods
  // ---------------------------------------------------------------------------

  double simulateRpm() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 800 + _noise(50),
        1 => 1200 + _noise(100),
        2 => 2200 + _noise(300),
        3 => 4500 + _noise(500),
        4 => 3800 + _noise(200),
        _ => 800 + _noise(50),
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 950 + _noise(70),
        1 => 2000 + _noise(200),
        2 => 2800 + _noise(300),
        3 => 3500 + _noise(200),
        4 => 1800 + _noise(150),
        _ => 950 + _noise(70),
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 1100 + _noise(30),    // Cold start high idle
        1 => 850 + _noise(20),     // Normal warm idle
        2 => 750 + _noise(150),    // Rough idle — RPM hunting!
        3 => 500 + _noise(100),    // Stall risk — RPM drops dangerously
        4 => 820 + _noise(30),     // Recovery after throttle blip
        _ => 850 + _noise(20),
      },
    };
  }

  double simulateSpeed() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 0,
        1 => 15 + _noise(5),
        2 => 48 + _noise(10),
        3 => 125 + _noise(15),
        4 => 115 + _noise(10),
        _ => 0,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 0,
        1 => 35 + _noise(8),
        2 => 18 + _noise(5),
        3 => 12 + _noise(3),
        4 => 30 + _noise(8),
        _ => 0,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 0,
        1 => 0,     // Still idling during warm-up
        2 => 0,     // Idle issue — stationary
        3 => 0,     // Stall risk — stationary
        4 => 0,     // Recovery — still stationary
        _ => 0,
      },
    };
  }

  double simulateCoolantTemp() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 25 + _noise(2),
        1 => 55 + _noise(3),
        2 => 85 + _noise(3),
        3 => 90 + _noise(2),
        4 => 91 + _noise(2),
        _ => 25,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 18 + _noise(2),
        1 => 55 + _noise(3),
        2 => 82 + _noise(3),
        3 => 100 + _noise(3), // OVERHEAT on hill!
        4 => 88 + _noise(3),
        _ => 18,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 20 + _noise(2),     // Cold
        1 => 72 + _noise(3),     // Warming up
        2 => 88 + _noise(2),     // Operating temp
        3 => 90 + _noise(2),     // Warm — not overheating
        4 => 89 + _noise(2),     // Stable
        _ => 88,
      },
    };
  }

  double simulateThrottle() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 0,
        1 => 12 + _noise(5),
        2 => 30 + _noise(10),
        3 => 72 + _noise(15),
        4 => 50 + _noise(10),
        _ => 0,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 0,
        1 => 25 + _noise(8),
        2 => 50 + _noise(10),
        3 => 75 + _noise(10),
        4 => 10 + _noise(5),
        _ => 0,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 2 + _noise(1),      // Slight open for fast idle
        1 => 0,                   // Closed at idle
        2 => 1 + _noise(2),      // Erratic — ISC hunting
        3 => 0,                   // Stuck near closed
        4 => 5 + _noise(2),      // Driver blips throttle
        _ => 0,
      },
    };
  }

  double simulateIntakePressure() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 33 + _noise(2),
        1 => 45 + _noise(5),
        2 => 85 + _noise(10),
        3 => 165 + _noise(15), // Full boost!
        4 => 145 + _noise(10),
        _ => 33,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 30 + _noise(2),
        1 => 58 + _noise(5),
        2 => 72 + _noise(8),
        3 => 85 + _noise(5),
        4 => 45 + _noise(5),
        _ => 30,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 35 + _noise(2),     // Normal idle vacuum
        1 => 32 + _noise(2),     // Good vacuum at warm idle
        2 => 42 + _noise(8),     // Fluctuating — possible air leak!
        3 => 55 + _noise(10),    // High MAP = low vacuum = air leak
        4 => 34 + _noise(3),     // Recovering
        _ => 32,
      },
    };
  }

  double simulateIntakeTemp() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 22 + _noise(2),
        1 => 28 + _noise(2),
        2 => 35 + _noise(3),
        3 => 45 + _noise(3),
        4 => 42 + _noise(3),
        _ => 22,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 15 + _noise(2),
        1 => 22 + _noise(2),
        2 => 28 + _noise(3),
        3 => 35 + _noise(3),
        4 => 25 + _noise(2),
        _ => 15,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 18 + _noise(2),
        1 => 25 + _noise(2),
        2 => 32 + _noise(3),
        3 => 38 + _noise(3),
        4 => 35 + _noise(2),
        _ => 25,
      },
    };
  }

  double simulateMaf() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 2.5 + _noise(0.3),
        1 => 8.0 + _noise(2),
        2 => 22.0 + _noise(5),
        3 => 55.0 + _noise(10),
        4 => 40.0 + _noise(8),
        _ => 2.5,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 2.5 + _noise(0.3),
        1 => 8.0 + _noise(2),
        2 => 22.0 + _noise(5),
        3 => 55.0 + _noise(10),
        4 => 40.0 + _noise(8),
        _ => 2.5,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 3.5 + _noise(0.3),   // Cold start — slightly higher
        1 => 2.8 + _noise(0.2),   // Normal warm idle
        2 => 2.2 + _noise(0.8),   // Erratic — low airflow!
        3 => 1.5 + _noise(0.5),   // Dangerously low — stall risk
        4 => 2.9 + _noise(0.3),   // Recovering
        _ => 2.8,
      },
    };
  }

  double simulateVoltage() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 14.2 + _noise(0.1),
        1 => 14.1 + _noise(0.1),
        2 => 14.2 + _noise(0.1),
        3 => 14.0 + _noise(0.1),
        4 => 11.2 + _noise(0.3), // VOLTAGE DROP!
        _ => 14.1,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 13.8 + _noise(0.2),
        1 => 14.0 + _noise(0.1),
        2 => 13.7 + _noise(0.2),
        3 => 13.4 + _noise(0.2),
        4 => 14.0 + _noise(0.1),
        _ => 13.8,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 14.0 + _noise(0.1),
        1 => 14.1 + _noise(0.1),
        2 => 13.9 + _noise(0.2),
        3 => 13.6 + _noise(0.3),  // Slight drop at very low RPM
        4 => 14.0 + _noise(0.1),
        _ => 14.0,
      },
    };
  }

  double simulateEngineLoad() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 15 + _noise(3),
        1 => 25 + _noise(5),
        2 => 45 + _noise(10),
        3 => 75 + _noise(10),
        4 => 60 + _noise(8),
        _ => 15,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 12 + _noise(3),
        1 => 38 + _noise(8),
        2 => 65 + _noise(10),
        3 => 90 + _noise(5), // Hill climb max load!
        4 => 20 + _noise(5),
        _ => 12,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 22 + _noise(3),     // Higher load at cold start
        1 => 15 + _noise(2),     // Normal idle load
        2 => 12 + _noise(8),     // Erratic load
        3 => 8 + _noise(5),      // Very low — engine struggling
        4 => 16 + _noise(3),     // Recovering
        _ => 15,
      },
    };
  }

  /// Simulate short-term fuel trim (Lacetti-specific, useful for all).
  /// Returns percentage: 0% = no correction, positive = adding fuel (lean),
  /// negative = removing fuel (rich).
  double simulateShortTermFuelTrim() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        0 => 2 + _noise(3),
        1 => 1 + _noise(2),
        2 => -1 + _noise(3),
        3 => 3 + _noise(4),
        4 => 5 + _noise(3),
        _ => 0,
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        0 => 3 + _noise(4),
        1 => 2 + _noise(3),
        2 => 1 + _noise(3),
        3 => 4 + _noise(3),
        4 => 1 + _noise(2),
        _ => 0,
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 5 + _noise(3),      // Cold enrichment correction
        1 => 2 + _noise(2),      // Normal
        2 => 8 + _noise(6),      // HIGH — ECU compensating for lean!
        3 => 15 + _noise(8),     // VERY HIGH — max correction, still lean
        4 => 4 + _noise(3),      // Settling
        _ => 2,
      },
    };
  }

  /// Simulate long-term fuel trim.
  /// Chronic lean condition shows as elevated positive LTFT.
  double simulateLongTermFuelTrim() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => switch (currentPhase) {
        _ => 1 + _noise(1),  // BMW: well-tuned, minimal LTFT
      },
      SimulatedVehicleType.lada => switch (currentPhase) {
        _ => 3 + _noise(2),  // Lada: slight positive bias (old engine)
      },
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 12 + _noise(1),     // ELEVATED — chronic lean condition!
        1 => 12 + _noise(1),     // Same — it's a learned value
        2 => 14 + _noise(2),     // Creeping higher
        3 => 16 + _noise(2),     // At limit — ECU can't compensate more
        4 => 13 + _noise(1),     // Still high — need repair
        _ => 12,
      },
    };
  }

  /// Simulate O2 sensor Bank 1 Sensor 1 voltage (pre-catalyst).
  /// Normal: oscillates 0.1-0.9V at ~1-2Hz when in closed loop.
  /// Lean condition: stuck low or slow oscillation.
  double simulateO2SensorB1S1() {
    return switch (vehicleType) {
      SimulatedVehicleType.bmw => 0.45 + _noise(0.35),  // Normal oscillation
      SimulatedVehicleType.lada => 0.40 + _noise(0.30),  // Slightly less range
      SimulatedVehicleType.lacetti => switch (currentPhase) {
        0 => 0.3 + _noise(0.1),    // Cold — not yet in closed loop
        1 => 0.45 + _noise(0.35),  // Normal oscillation
        2 => 0.25 + _noise(0.15),  // BIASED LOW — lean mixture!
        3 => 0.15 + _noise(0.08),  // STUCK LOW — severe lean
        4 => 0.40 + _noise(0.30),  // Recovering oscillation
        _ => 0.45,
      },
    };
  }

  /// Generate small random noise around zero with given amplitude.
  double _noise(double amplitude) {
    return (rng.nextDouble() * 2 - 1) * amplitude;
  }
}
