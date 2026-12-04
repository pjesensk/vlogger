import 'package:flutter/foundation.dart' show kReleaseMode;

/// Application-wide configuration constants.
///
/// Sensitive values are loaded from compile-time environment variables
/// via `--dart-define`. See README for production deployment instructions.
class AppConfig {
  AppConfig._();

  // --- Adapter Source ---

  /// Adapter transport: `ble` (default, physical ELM327 BLE adapter) or `tcp`
  /// (ELM327 text protocol over a TCP socket, e.g. the SimHub simulator in
  /// `simhub/` or a Wi-Fi adapter).
  ///
  /// Select at build time: `--dart-define=ADAPTER_SOURCE=tcp`.
  static const String adapterSource = String.fromEnvironment(
    'ADAPTER_SOURCE',
    defaultValue: 'ble',
  );

  /// `host:port` used when [adapterSource] is `tcp`. The default reaches a
  /// SimHub container published on the host's port 35000 from the Android
  /// emulator (10.0.2.2 is the emulator's alias for the host loopback).
  /// Override with `--dart-define=TCP_ADAPTER_ENDPOINT=192.168.0.10:35000`.
  static const String tcpAdapterEndpoint = String.fromEnvironment(
    'TCP_ADAPTER_ENDPOINT',
    defaultValue: '10.0.2.2:35000',
  );

  /// Whether the TCP adapter transport is active.
  ///
  /// TCP is unauthenticated plaintext, so it is a development path only and is
  /// ignored in release builds (the cleartext/INTERNET permission is likewise
  /// declared only in the debug and profile manifests).
  static bool get useTcpAdapter =>
      adapterSource.toLowerCase() == 'tcp' && !kReleaseMode;

  // --- Bluetooth ---

  /// Known device name prefixes for ELM327 BLE adapters.
  /// Used to highlight likely OBD devices in scan results.
  /// The Vgate iCar Pro BLE 4.0 typically advertises as "iCar Pro" or "Vgate".
  static const List<String> knownElm327DevicePrefixes = [
    'iCar',
    'Vgate',
    'V-LINK',
    'IOS-Vlink',
    'Vlink',
    'OBDII',
    'OBD',
    'ELM327',
  ];

  /// Bluetooth connection timeout in seconds.
  static const int btConnectionTimeoutSec = 10;

  /// Maximum auto-reconnect attempts before giving up.
  static const int btMaxReconnectAttempts = 3;

  /// Delay between reconnect attempts (milliseconds).
  static const int btReconnectDelayMs = 2000;

  // --- OBD Telemetry ---

  /// Default telemetry polling frequency in Hz (queries per second).
  static const int defaultPollingFrequencyHz = 5;

  /// Maximum supported polling frequency.
  static const int maxPollingFrequencyHz = 10;

  /// Minimum supported polling frequency.
  static const int minPollingFrequencyHz = 1;

  /// ELM327 command response timeout in milliseconds.
  /// DTC reads and protocol auto-detection can take 5-10 seconds on first query.
  /// The Vgate iCar Pro BLE sends fragmented responses over many BLE packets.
  static const int elmResponseTimeoutMs = 10000;

  /// Number of automatic retries for OBD commands that timeout or fail.
  /// The first query after connection often fails while the adapter
  /// auto-detects the vehicle's communication protocol.
  static const int obdCommandMaxRetries = 3;

  /// Delay between OBD command retries in milliseconds.
  static const int obdCommandRetryDelayMs = 1000;

  // --- Backend / OTLP ---

  /// Default OTLP endpoint URL.
  /// Configurable via Settings screen per FR-505 (backlog).
  static const String defaultOtlpEndpoint = 'http://192.168.1.100:4318';

  /// OTLP export path for metrics.
  static const String otlpMetricsPath = '/v1/metrics';

  /// Maximum batch size for OTLP upload (number of metric points).
  static const int otlpMaxBatchSize = 500;

  /// Interval between upload attempts when WiFi is available (seconds).
  static const int otlpUploadIntervalSec = 30;

  // --- InfluxDB Direct Write ---

  /// InfluxDB base URL for direct telemetry upload.
  /// In development, this points to the Docker-hosted InfluxDB instance.
  /// Can be overridden via `--dart-define=INFLUXDB_URL=...` at build time.
  static const String influxDbUrl = String.fromEnvironment(
    'INFLUXDB_URL',
    defaultValue: 'http://localhost:8086',
  );

  /// InfluxDB organization name.
  static const String influxDbOrg = String.fromEnvironment(
    'INFLUXDB_ORG',
    defaultValue: 'vlogger',
  );

  /// InfluxDB bucket for telemetry data.
  static const String influxDbBucket = String.fromEnvironment(
    'INFLUXDB_BUCKET',
    defaultValue: 'telemetry',
  );

  /// InfluxDB auth token.
  /// Must match INFLUXDB_TOKEN in backend/.env
  /// Loaded from compile-time environment for production (ISO 26262 traceability).
  static const String influxDbToken = String.fromEnvironment(
    'INFLUXDB_TOKEN',
    defaultValue: 'changeme-influx-admin-token',
  );

  // --- Local Storage ---

  /// Database file name for Drift/SQLite.
  static const String databaseName = 'vlogger.db';

  /// Default data retention period in days.
  static const int dataRetentionDays = 365;

  // --- UI ---

  /// App name displayed in UI.
  static const String appName = 'VLogger';

  /// App version (mirrors pubspec.yaml).
  static const String appVersion = '0.1.0';
}
