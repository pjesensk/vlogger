/// Historical session browser screen — view past logging sessions.
///
/// Implements: FR-404 (allow browsing historical logged sessions)
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/logging_session.dart';
import '../../providers/telemetry_providers.dart';

/// Screen showing a list of past telemetry logging sessions.
class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionsListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Session History'),
      ),
      body: sessionsAsync.when(
        data: (sessions) {
          if (sessions.isEmpty) {
            return const _EmptyState();
          }
          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: sessions.length,
            itemBuilder: (context, index) {
              return _SessionTile(session: sessions[index]);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text('Error loading sessions:\n$err',
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => ref.invalidate(sessionsListProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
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
          Icon(Icons.history, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            'No sessions yet',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.grey.shade600,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Start a telemetry recording to see sessions here',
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
// Session List Tile
// =============================================================================

class _SessionTile extends StatelessWidget {
  final LoggingSession session;

  const _SessionTile({required this.session});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: _statusIcon(),
        title: Text(
          _formatDate(session.startTime),
          style: theme.textTheme.titleSmall,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${session.vehicleName} • ${session.readingCount} readings',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Duration: ${session.durationFormatted} • ${session.frequencyHz} Hz',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.grey,
              ),
            ),
          ],
        ),
        trailing: _syncBadge(theme),
        isThreeLine: true,
        onTap: () {
          // Session detail navigation deferred to Phase G (FR-601).
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Session detail view coming in Phase G'),
              duration: const Duration(seconds: 1),
            ),
          );
        },
      ),
    );
  }

  Widget _statusIcon() {
    final (icon, color) = switch (session.status) {
      SessionStatus.active => (Icons.fiber_manual_record, Colors.red),
      SessionStatus.stopped => (Icons.check_circle, Colors.green),
      SessionStatus.interrupted => (Icons.error, Colors.orange),
      SessionStatus.uploaded => (Icons.cloud_done, Colors.blue),
    };

    return Icon(icon, color: color, size: 28);
  }

  Widget _syncBadge(ThemeData theme) {
    if (session.status == SessionStatus.uploaded) {
      return const Tooltip(
        message: 'Uploaded to backend',
        child: Icon(Icons.cloud_done, color: Colors.green, size: 20),
      );
    }
    return const Tooltip(
      message: 'Not yet synced',
      child: Icon(Icons.cloud_off, color: Colors.grey, size: 20),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.year}-${_pad(dt.month)}-${_pad(dt.day)} '
        '${_pad(dt.hour)}:${_pad(dt.minute)}';
  }

  String _pad(int n) => n.toString().padLeft(2, '0');
}
