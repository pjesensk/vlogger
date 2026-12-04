import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/obd_repository_impl.dart';
import '../../domain/entities/dtc.dart';
import '../../domain/repositories/obd_repository.dart';
import '../../domain/usecases/clear_dtc.dart';
import '../../domain/usecases/read_dtc.dart';
import '../../domain/usecases/read_pending_dtc.dart';
import 'bluetooth_providers.dart';

// --- Repository Provider ---

/// Provider for the OBD repository implementation.
/// Depends on an active Bluetooth connection (Phase A).
final obdRepositoryProvider = Provider<ObdRepository>((ref) {
  final btRepository = ref.watch(bluetoothRepositoryProvider);
  return ObdRepositoryImpl(btRepository);
});

// --- Use Case Providers ---

/// Provider for the ReadDtc use case.
final readDtcUseCaseProvider = Provider<ReadDtc>((ref) {
  return ReadDtc(ref.watch(obdRepositoryProvider));
});

/// Provider for the ReadPendingDtc use case.
final readPendingDtcUseCaseProvider = Provider<ReadPendingDtc>((ref) {
  return ReadPendingDtc(ref.watch(obdRepositoryProvider));
});

/// Provider for the ClearDtc use case.
final clearDtcUseCaseProvider = Provider<ClearDtc>((ref) {
  return ClearDtc(ref.watch(obdRepositoryProvider));
});

// --- State Providers ---

/// Holds the list of stored DTCs from the last read operation.
final storedDtcsProvider = StateProvider<List<Dtc>>((ref) => []);

/// Holds the list of pending DTCs from the last read operation.
final pendingDtcsProvider = StateProvider<List<Dtc>>((ref) => []);

/// Error message for diagnostics operations.
final diagnosticsErrorProvider = StateProvider<String?>((ref) => null);

/// Whether a diagnostics operation is currently in progress.
final diagnosticsLoadingProvider = StateProvider<bool>((ref) => false);

/// Log of DTC events (read/clear operations).
/// Verifies: FR-207
final dtcEventLogProvider = StateProvider<List<DtcEvent>>((ref) => []);

// --- Diagnostics Controller ---

/// Controller that manages DTC operations and state.
///
/// Provides methods for:
/// - Reading stored DTCs (B.1)
/// - Reading pending DTCs (B.2)
/// - Clearing DTCs (B.5)
/// - Logging DTC events (B.8)
///
/// Verifies: FR-201, FR-202, FR-205, FR-206, FR-207
final diagnosticsControllerProvider =
    StateNotifierProvider<DiagnosticsController, DiagnosticsState>((ref) {
      return DiagnosticsController(ref);
    });

/// State for the diagnostics screen.
class DiagnosticsState {
  final List<Dtc> storedDtcs;
  final List<Dtc> pendingDtcs;
  final bool isLoading;
  final String? error;
  final List<DtcEvent> eventLog;

  /// Whether a scan has been performed. Used to show "No DTCs found"
  /// vs the initial "tap to scan" placeholder. Verifies: FR-208.
  final bool hasScanned;

  const DiagnosticsState({
    this.storedDtcs = const [],
    this.pendingDtcs = const [],
    this.isLoading = false,
    this.error,
    this.eventLog = const [],
    this.hasScanned = false,
  });

  DiagnosticsState copyWith({
    List<Dtc>? storedDtcs,
    List<Dtc>? pendingDtcs,
    bool? isLoading,
    String? error,
    List<DtcEvent>? eventLog,
    bool? hasScanned,
  }) {
    return DiagnosticsState(
      storedDtcs: storedDtcs ?? this.storedDtcs,
      pendingDtcs: pendingDtcs ?? this.pendingDtcs,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      eventLog: eventLog ?? this.eventLog,
      hasScanned: hasScanned ?? this.hasScanned,
    );
  }

  /// All DTCs combined (stored + pending), for display purposes.
  List<Dtc> get allDtcs => [...storedDtcs, ...pendingDtcs];

  /// Total count of all DTCs.
  int get totalCount => storedDtcs.length + pendingDtcs.length;
}

/// Controller that orchestrates DTC read/clear operations.
class DiagnosticsController extends StateNotifier<DiagnosticsState> {
  final Ref _ref;

  DiagnosticsController(this._ref) : super(const DiagnosticsState());

  /// Read all DTCs (both stored and pending) from the vehicle ECU.
  ///
  /// Sends Mode 03 and Mode 07 commands sequentially.
  /// Updates state with results and logs the event.
  ///
  /// Verifies: FR-201, FR-202, FR-207
  Future<void> readAllDtcs() async {
    state = state.copyWith(isLoading: true, error: null);

    final readDtc = _ref.read(readDtcUseCaseProvider);
    final readPendingDtc = _ref.read(readPendingDtcUseCaseProvider);

    // Read stored DTCs (Mode 03)
    final storedResult = await readDtc();
    List<Dtc> storedDtcs = [];
    String? error;

    storedResult.fold(
      (failure) {
        error = failure.when(
          bluetooth: (message) => message,
          obd: (message, _) => message,
          database: (message) => message,
          network: (message, _) => message,
          unexpected: (message) => message,
        );
      },
      (dtcs) {
        storedDtcs = dtcs;
      },
    );

    // Read pending DTCs (Mode 07) — only if stored read succeeded
    List<Dtc> pendingDtcs = [];
    if (error == null) {
      final pendingResult = await readPendingDtc();
      pendingResult.fold(
        (failure) {
          // Non-fatal: some vehicles don't support Mode 07
          // Just log but don't fail the whole operation
        },
        (dtcs) {
          pendingDtcs = dtcs;
        },
      );
    }

    // Log the event
    final allDtcs = [...storedDtcs, ...pendingDtcs];
    final event = DtcEvent(
      timestamp: DateTime.now(),
      type: DtcEventType.read,
      dtcs: allDtcs,
    );

    state = state.copyWith(
      storedDtcs: storedDtcs,
      pendingDtcs: pendingDtcs,
      isLoading: false,
      error: error,
      eventLog: [...state.eventLog, event],
      hasScanned: true,
    );
  }

  /// Clear all DTCs from the vehicle ECU.
  ///
  /// ⚠️ This is irreversible and resets readiness monitors.
  /// Caller should have already confirmed with the user (FR-206).
  ///
  /// Verifies: FR-205, FR-207
  Future<void> clearAllDtcs() async {
    state = state.copyWith(isLoading: true, error: null);

    final clearDtc = _ref.read(clearDtcUseCaseProvider);
    final result = await clearDtc();

    result.fold(
      (failure) {
        final error = failure.when(
          bluetooth: (message) => message,
          obd: (message, _) => message,
          database: (message) => message,
          network: (message, _) => message,
          unexpected: (message) => message,
        );
        state = state.copyWith(isLoading: false, error: error);
      },
      (_) {
        // Log the clear event
        final event = DtcEvent(
          timestamp: DateTime.now(),
          type: DtcEventType.cleared,
          dtcs: state.allDtcs, // Record what was cleared
        );

        state = state.copyWith(
          storedDtcs: [],
          pendingDtcs: [],
          isLoading: false,
          error: null,
          eventLog: [...state.eventLog, event],
        );
      },
    );
  }

  /// Clear the error state.
  void clearError() {
    state = state.copyWith(error: null);
  }
}
