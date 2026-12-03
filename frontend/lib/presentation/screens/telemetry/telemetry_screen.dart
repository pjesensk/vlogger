/// Telemetry screen — live vehicle data display with logging controls.
///
/// Implements: FR-301 (real-time vehicle data display)
/// Implements: FR-310 (configurable logging frequency)
/// Implements: NFR-08 (operable while driving: large touch targets, minimal interaction)
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/vehicle_profile.dart';
import '../../providers/diagnostics_providers.dart';
import '../../providers/telemetry_providers.dart';
import '../sessions/sessions_screen.dart';
import 'telemetry_event_log.dart';

/// Main telemetry screen showing live PID data and logging controls.
class TelemetryScreen extends ConsumerWidget {
  const TelemetryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetryState = ref.watch(telemetryControllerProvider);
    final profileAsync = ref.watch(vehicleProfileProvider);
    final frequency = ref.watch(loggingFrequencyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Telemetry'),
        actions: [
          _SyncButton(),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Session history',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SessionsScreen()),
            ),
          ),
          _FrequencySelector(frequency: frequency),
        ],
      ),
      body: Column(
        children: [
          _StatusBar(state: telemetryState, frequency: frequency),
          const _DtcBanner(),
          if (telemetryState.error != null)
            _ErrorBanner(ref: ref, error: telemetryState.error!),
          Expanded(
            child: telemetryState.eventLog.isEmpty
                ? const _EmptyState()
                : TelemetryEventLog(entries: telemetryState.eventLog),
          ),
        ],
      ),
      floatingActionButton: profileAsync.when(
        data: (profile) => _LoggingFAB(
          isLogging: telemetryState.isLogging,
          profile: profile,
          frequency: frequency,
        ),
        loading: () => const FloatingActionButton(
          onPressed: null,
          child: CircularProgressIndicator(),
        ),
        error: (_, _) => null,
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}

/// Frequency selector popup menu.
class _FrequencySelector extends ConsumerWidget {
  final int frequency;
  const _FrequencySelector({required this.frequency});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<int>(
      icon: const Icon(Icons.speed),
      tooltip: 'Logging frequency',
      onSelected: (hz) =>
          ref.read(loggingFrequencyProvider.notifier).state = hz,
      itemBuilder: (_) => [1, 2, 5, 10]
          .map((hz) => PopupMenuItem(
                value: hz,
                child: Text('$hz Hz${hz == frequency ? ' ✓' : ''}'),
              ))
          .toList(),
    );
  }
}

/// Error banner shown when telemetry has an error.
class _ErrorBanner extends StatelessWidget {
  final WidgetRef ref;
  final String error;
  const _ErrorBanner({required this.ref, required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      content: Text(error),
      backgroundColor: Colors.red.shade50,
      actions: [
        TextButton(
          onPressed: () =>
              ref.read(telemetryControllerProvider.notifier).clearError(),
          child: const Text('DISMISS'),
        ),
      ],
    );
  }
}

// =============================================================================
// Status Bar
// =============================================================================

class _StatusBar extends StatelessWidget {
  final TelemetryState state;
  final int frequency;

  const _StatusBar({required this.state, required this.frequency});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: state.isLogging ? Colors.green.shade50 : Colors.grey.shade100,
      child: Row(
        children: [
          // Status indicator
          Icon(
            state.isLogging ? Icons.fiber_manual_record : Icons.stop_circle,
            color: state.isLogging ? Colors.red : Colors.grey,
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            state.isLogging ? 'RECORDING' : 'IDLE',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: state.isLogging ? Colors.red : Colors.grey,
            ),
          ),

          const Spacer(),

          // Session info
          if (state.activeSession != null) ...[
            Text(
              state.activeSession!.durationFormatted,
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(width: 16),
          ],

          // Reading count
          Text(
            '${state.totalReadingsThisSession} readings',
            style: theme.textTheme.labelSmall,
          ),
          const SizedBox(width: 8),
          Text(
            '@ $frequency Hz',
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.blue,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Empty State
// =============================================================================

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.analytics_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            'No telemetry data',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.grey.shade600,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Press the record button to start logging',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey.shade500,
                ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Logging FAB (NFR-08: large, prominent action button)
// =============================================================================

class _LoggingFAB extends ConsumerWidget {
  final bool isLogging;
  final VehicleProfile profile;
  final int frequency;

  const _LoggingFAB({
    required this.isLogging,
    required this.profile,
    required this.frequency,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: 72,
      height: 72,
      child: FloatingActionButton.large(
        heroTag: 'telemetry_fab',
        onPressed: () => _toggle(ref),
        backgroundColor: isLogging ? Colors.red : Colors.green,
        child: Icon(
          isLogging ? Icons.stop : Icons.fiber_manual_record,
          size: 36,
          color: Colors.white,
        ),
      ),
    );
  }

  void _toggle(WidgetRef ref) {
    final controller = ref.read(telemetryControllerProvider.notifier);
    if (isLogging) {
      controller.stopLogging();
    } else {
      controller.startLogging(
        profile: profile,
        frequencyHz: frequency,
      );
    }
  }
}

// =============================================================================
// DTC Banner — shows active fault codes in telemetry view
// =============================================================================

class _DtcBanner extends ConsumerWidget {
  const _DtcBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diagState = ref.watch(diagnosticsControllerProvider);

    if (diagState.storedDtcs.isEmpty && diagState.pendingDtcs.isEmpty) {
      return const SizedBox.shrink();
    }

    final allDtcs = diagState.allDtcs;
    final dtcCodes = allDtcs.map((d) => d.code).join(', ');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.orange.shade100,
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded,
              color: Colors.orange.shade800, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '⚠️ Active DTCs (${allDtcs.length}): $dtcCodes',
              style: TextStyle(
                color: Colors.orange.shade900,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () {
              // Navigate to diagnostics tab
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
            child: Text(
              'VIEW',
              style: TextStyle(
                color: Colors.orange.shade900,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Sync/Upload Button — uploads session data to InfluxDB via backend
// =============================================================================

class _SyncButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uploadState = ref.watch(uploadControllerProvider);
    final telemetryState = ref.watch(telemetryControllerProvider);

    return IconButton(
      icon: uploadState.isUploading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.cloud_upload),
      tooltip: 'Sync session to backend',
      onPressed: uploadState.isUploading
          ? null
          : () => _syncData(context, ref, telemetryState),
    );
  }

  Future<void> _syncData(
    BuildContext context,
    WidgetRef ref,
    TelemetryState telemetryState,
  ) async {
    final session = telemetryState.activeSession;
    if (session?.id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active session to sync'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final profileFilename = ref.read(selectedProfileFilenameProvider);
    final vehicleId =
        profileFilename.replaceAll('.yaml', '');

    final success =
        await ref.read(uploadControllerProvider.notifier).uploadSession(
              sessionId: session!.id!,
              vehicleId: vehicleId,
            );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? 'Data synced to backend successfully'
                : 'Sync failed — check backend connection',
          ),
          backgroundColor: success ? Colors.green : Colors.red,
        ),
      );
    }
  }
}
