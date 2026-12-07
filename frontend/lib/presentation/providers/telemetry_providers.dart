/// Riverpod providers for telemetry logging functionality.
///
/// Implements: FR-301 (real-time vehicle data)
/// Implements: FR-310 (configurable logging frequency)
/// Implements: FR-401 (local caching)
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/pid_parser.dart';
import '../../core/utils/vehicle_profile_loader.dart';
import '../../data/datasources/influxdb_uploader.dart';
import '../../data/datasources/local_db/app_database.dart';
import '../../data/repositories/telemetry_repository_impl.dart';
import '../../domain/entities/logging_session.dart';
import '../../domain/entities/vehicle_profile.dart';
import '../../domain/repositories/telemetry_repository.dart';
import 'bluetooth_providers.dart';

// =============================================================================
// Infrastructure Providers
// =============================================================================

/// Singleton database instance.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

/// Vehicle profile loader.
final vehicleProfileLoaderProvider = Provider<VehicleProfileLoader>((ref) {
  return VehicleProfileLoader();
});

/// Telemetry repository.
final telemetryRepositoryProvider = Provider<TelemetryRepository>((ref) {
  final btRepo = ref.watch(bluetoothRepositoryProvider);
  final db = ref.watch(appDatabaseProvider);
  final repo = TelemetryRepositoryImpl(btRepository: btRepo, database: db);
  ref.onDispose(() => repo.dispose());
  return repo;
});

// =============================================================================
// Vehicle Profile Providers
// =============================================================================

/// Available vehicle profile filenames, discovered from the asset manifest.
final availableProfilesProvider = FutureProvider<List<String>>((ref) {
  return ref.watch(vehicleProfileLoaderProvider).listProfileFilenames();
});

/// Currently selected vehicle profile filename.
final selectedProfileFilenameProvider = StateProvider<String>((ref) {
  return 'lada_niva.yaml'; // Default
});

/// Loaded vehicle profile (async).
final vehicleProfileProvider = FutureProvider<VehicleProfile>((ref) async {
  final loader = ref.watch(vehicleProfileLoaderProvider);
  final filename = ref.watch(selectedProfileFilenameProvider);
  return loader.loadProfile(filename);
});

// =============================================================================
// Telemetry State
// =============================================================================

/// Current logging frequency in Hz.
final loggingFrequencyProvider = StateProvider<int>((ref) => 5);

/// Supported PIDs discovered from the vehicle.
final supportedPidsProvider = StateProvider<Set<String>>((ref) => {});

/// State for the telemetry controller.
class TelemetryState {
  final LoggingSession? activeSession;
  final Map<String, PidReading> latestReadings;
  final bool isLogging;
  final bool isDiscovering;
  final String? error;
  final int totalReadingsThisSession;

  /// Continuous event log of all readings for display (FR-311).
  /// Newest entries are at the end (appended). UI auto-scrolls to bottom.
  final List<TelemetryLogEntry> eventLog;

  /// Maximum log entries to retain in memory (prevents unbounded growth).
  static const int maxLogEntries = 5000;

  const TelemetryState({
    this.activeSession,
    this.latestReadings = const {},
    this.isLogging = false,
    this.isDiscovering = false,
    this.error,
    this.totalReadingsThisSession = 0,
    this.eventLog = const [],
  });

  TelemetryState copyWith({
    LoggingSession? activeSession,
    Map<String, PidReading>? latestReadings,
    bool? isLogging,
    bool? isDiscovering,
    String? error,
    int? totalReadingsThisSession,
    List<TelemetryLogEntry>? eventLog,
    bool clearError = false,
    bool clearSession = false,
  }) {
    return TelemetryState(
      activeSession: clearSession
          ? null
          : (activeSession ?? this.activeSession),
      latestReadings: latestReadings ?? this.latestReadings,
      isLogging: isLogging ?? this.isLogging,
      isDiscovering: isDiscovering ?? this.isDiscovering,
      error: clearError ? null : (error ?? this.error),
      totalReadingsThisSession:
          totalReadingsThisSession ?? this.totalReadingsThisSession,
      eventLog: eventLog ?? this.eventLog,
    );
  }
}

/// A single entry in the telemetry event log (FR-311).
class TelemetryLogEntry {
  final DateTime timestamp;
  final String pidName;
  final String pid;
  final double value;
  final String unit;

  const TelemetryLogEntry({
    required this.timestamp,
    required this.pidName,
    required this.pid,
    required this.value,
    required this.unit,
  });

  /// Formatted log line: "HH:MM:SS.mmm | RPM: 850 rpm"
  String get formatted {
    final ts =
        '${_pad(timestamp.hour)}:${_pad(timestamp.minute)}:'
        '${_pad(timestamp.second)}.${_pad3(timestamp.millisecond)}';
    final val = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(1);
    return '$ts | $pidName: $val $unit';
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');
  static String _pad3(int n) => n.toString().padLeft(3, '0');
}

/// Main telemetry controller — manages logging sessions and live data.
class TelemetryController extends StateNotifier<TelemetryState> {
  final TelemetryRepository _repository;
  StreamSubscription<PidReading>? _telemetrySubscription;

  TelemetryController(this._repository) : super(const TelemetryState()) {
    _listenToTelemetryStream();
  }

  /// Subscribe to live telemetry readings.
  /// Appends each reading to the event log (FR-311) and updates latest values.
  void _listenToTelemetryStream() {
    _telemetrySubscription = _repository.telemetryStream.listen(
      (reading) {
        final updatedReadings = Map<String, PidReading>.from(
          state.latestReadings,
        );
        updatedReadings[reading.pid.pid] = reading;

        // Append to event log (FR-311)
        final logEntry = TelemetryLogEntry(
          timestamp: DateTime.now(),
          pidName: reading.pid.name,
          pid: reading.pid.pid,
          value: reading.value,
          unit: reading.pid.unit,
        );

        // Trim log if exceeding max (prevent unbounded memory growth)
        var updatedLog = [...state.eventLog, logEntry];
        if (updatedLog.length > TelemetryState.maxLogEntries) {
          updatedLog = updatedLog.sublist(
            updatedLog.length - TelemetryState.maxLogEntries,
          );
        }

        state = state.copyWith(
          latestReadings: updatedReadings,
          totalReadingsThisSession: state.totalReadingsThisSession + 1,
          eventLog: updatedLog,
        );
      },
      onError: (error) {
        state = state.copyWith(error: 'Telemetry stream error: $error');
      },
    );
  }

  /// Discover supported PIDs from the connected vehicle.
  Future<Set<String>> discoverPids() async {
    state = state.copyWith(isDiscovering: true, clearError: true);

    final result = await _repository.discoverSupportedPids();
    return result.fold(
      (failure) {
        state = state.copyWith(
          isDiscovering: false,
          error: 'PID discovery failed: ${failure.toString()}',
        );
        return {};
      },
      (pids) {
        state = state.copyWith(isDiscovering: false);
        return pids;
      },
    );
  }

  /// Start a logging session.
  Future<void> startLogging({
    required VehicleProfile profile,
    required int frequencyHz,
    List<PidDefinition>? pidsToLog,
  }) async {
    state = state.copyWith(clearError: true);

    final pids = pidsToLog ?? profile.standardPids;

    final result = await _repository.startSession(
      profile: profile,
      frequencyHz: frequencyHz,
      pidsToLog: pids,
    );

    result.fold(
      (failure) {
        state = state.copyWith(
          error: 'Failed to start logging: ${failure.toString()}',
        );
      },
      (session) {
        state = state.copyWith(
          activeSession: session,
          isLogging: true,
          totalReadingsThisSession: 0,
          latestReadings: {},
        );
      },
    );
  }

  /// Stop the current logging session.
  Future<void> stopLogging() async {
    final session = state.activeSession;
    if (session?.id == null) return;

    final result = await _repository.stopSession(session!.id!);

    result.fold(
      (failure) {
        state = state.copyWith(
          error: 'Failed to stop logging: ${failure.toString()}',
        );
      },
      (stoppedSession) {
        state = state.copyWith(activeSession: stoppedSession, isLogging: false);
      },
    );
  }

  /// Query a single PID (one-shot, not logging).
  Future<PidReading?> querySinglePid(PidDefinition pid) async {
    final result = await _repository.queryPid(pid);
    return result.fold(
      (failure) {
        state = state.copyWith(
          error: 'PID query failed: ${failure.toString()}',
        );
        return null;
      },
      (reading) {
        final updatedReadings = Map<String, PidReading>.from(
          state.latestReadings,
        );
        updatedReadings[reading.pid.pid] = reading;
        state = state.copyWith(latestReadings: updatedReadings);
        return reading;
      },
    );
  }

  /// Clear the error message.
  void clearError() {
    state = state.copyWith(clearError: true);
  }

  @override
  void dispose() {
    _telemetrySubscription?.cancel();
    super.dispose();
  }
}

/// Provider for the telemetry controller.
final telemetryControllerProvider =
    StateNotifierProvider<TelemetryController, TelemetryState>((ref) {
      final repository = ref.watch(telemetryRepositoryProvider);
      return TelemetryController(repository);
    });

// =============================================================================
// Historical Sessions Provider
// =============================================================================

/// Provider for historical logging sessions (sorted newest first).
final sessionsListProvider = FutureProvider<List<LoggingSession>>((ref) async {
  final repository = ref.watch(telemetryRepositoryProvider);
  final result = await repository.getAllSessions();
  return result.fold((_) => <LoggingSession>[], (sessions) {
    // Sort newest first
    final sorted = List<LoggingSession>.from(sessions)
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    return sorted;
  });
});

// =============================================================================
// InfluxDB Settings Providers (runtime-configurable)
// =============================================================================

/// Runtime-configurable InfluxDB URL.
final influxDbUrlProvider = StateProvider<String>((ref) {
  return AppConfig.influxDbUrl;
});

/// Runtime-configurable InfluxDB organization.
final influxDbOrgProvider = StateProvider<String>((ref) {
  return AppConfig.influxDbOrg;
});

/// Runtime-configurable InfluxDB bucket.
final influxDbBucketProvider = StateProvider<String>((ref) {
  return AppConfig.influxDbBucket;
});

/// Runtime-configurable InfluxDB token.
final influxDbTokenProvider = StateProvider<String>((ref) {
  return AppConfig.influxDbToken;
});

// =============================================================================
// InfluxDB Upload Provider
// =============================================================================

/// InfluxDB uploader instance — recreated when settings change.
final influxDbUploaderProvider = Provider<InfluxDbUploader>((ref) {
  final url = ref.watch(influxDbUrlProvider);
  final org = ref.watch(influxDbOrgProvider);
  final bucket = ref.watch(influxDbBucketProvider);
  final token = ref.watch(influxDbTokenProvider);

  final uploader = InfluxDbUploader(
    baseUrl: url,
    org: org,
    bucket: bucket,
    token: token,
  );
  ref.onDispose(() => uploader.dispose());
  return uploader;
});

/// Upload state for UI feedback.
class UploadState {
  final bool isUploading;
  final int? lastUploadCount;
  final String? error;
  final DateTime? lastUploadTime;

  const UploadState({
    this.isUploading = false,
    this.lastUploadCount,
    this.error,
    this.lastUploadTime,
  });

  UploadState copyWith({
    bool? isUploading,
    int? lastUploadCount,
    String? error,
    DateTime? lastUploadTime,
    bool clearError = false,
  }) {
    return UploadState(
      isUploading: isUploading ?? this.isUploading,
      lastUploadCount: lastUploadCount ?? this.lastUploadCount,
      error: clearError ? null : (error ?? this.error),
      lastUploadTime: lastUploadTime ?? this.lastUploadTime,
    );
  }
}

/// Controller for uploading session telemetry to backend InfluxDB.
class UploadController extends StateNotifier<UploadState> {
  final InfluxDbUploader _uploader;
  final TelemetryRepository _repository;

  UploadController(this._uploader, this._repository)
    : super(const UploadState());

  /// Upload all readings from a specific session.
  Future<bool> uploadSession({
    required int sessionId,
    required String vehicleId,
  }) async {
    state = state.copyWith(isUploading: true, clearError: true);

    // Flush any buffered readings to DB before reading session data
    await _repository.flushBuffer();

    final result = await _repository.getSessionReadings(sessionId);

    return result.fold(
      (failure) {
        state = state.copyWith(
          isUploading: false,
          error: 'Failed to load readings: ${failure.toString()}',
        );
        return false;
      },
      (readings) async {
        if (readings.isEmpty) {
          // The uploader treats an empty list as success and sends nothing: that must not look like a sync.
          state = state.copyWith(
            isUploading: false,
            error: 'No readings stored for this session — nothing uploaded',
          );
          return false;
        }
        final success = await _uploader.uploadReadings(
          vehicleId: vehicleId,
          readings: readings,
        );

        if (success) {
          state = state.copyWith(
            isUploading: false,
            lastUploadCount: readings.length,
            lastUploadTime: DateTime.now(),
          );
        } else {
          state = state.copyWith(
            isUploading: false,
            error: 'Upload failed — backend may be unreachable',
          );
        }
        return success;
      },
    );
  }
}

/// Provider for the upload controller.
final uploadControllerProvider =
    StateNotifierProvider<UploadController, UploadState>((ref) {
      final uploader = ref.watch(influxDbUploaderProvider);
      final repository = ref.watch(telemetryRepositoryProvider);
      return UploadController(uploader, repository);
    });
