/// Diagnostics helper widgets — event log sheet and error banner.
///
/// Implements: FR-207 (DTC event logging with timestamps)
library;

import 'package:flutter/material.dart';

import '../../../domain/entities/dtc.dart';

/// Event log bottom sheet showing history of DTC operations.
///
/// Verifies: FR-207 (DTC event logging with timestamps)
class EventLogSheet extends StatelessWidget {
  final List<DtcEvent> events;

  const EventLogSheet({super.key, required this.events});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Event Log', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24.0),
              child: Center(
                child: Text(
                  'No events recorded yet',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: events.length,
                itemBuilder: (context, index) {
                  final event = events[events.length - 1 - index];
                  return _buildEventTile(event);
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEventTile(DtcEvent event) {
    final isRead = event.type == DtcEventType.read;
    return ListTile(
      leading: Icon(
        isRead ? Icons.search : Icons.delete_forever,
        color: isRead ? Colors.blue : Colors.red,
      ),
      title: Text(
        '${isRead ? "Read" : "Cleared"}: '
        '${event.dtcs.length} DTC${event.dtcs.length == 1 ? "" : "s"}',
      ),
      subtitle: Text(
        _formatTimestamp(event.timestamp),
        style: const TextStyle(fontSize: 12),
      ),
      trailing: event.dtcs.isNotEmpty
          ? Text(
              event.dtcs.map((d) => d.code).join(', '),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            )
          : null,
    );
  }

  String _formatTimestamp(DateTime ts) {
    return '${ts.year}-${_pad(ts.month)}-${_pad(ts.day)} '
        '${_pad(ts.hour)}:${_pad(ts.minute)}:${_pad(ts.second)}';
  }

  String _pad(int n) => n.toString().padLeft(2, '0');
}

/// Error banner for diagnostics operations.
class DiagnosticsErrorBanner extends StatelessWidget {
  final String message;

  const DiagnosticsErrorBanner({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      backgroundColor: Theme.of(context).colorScheme.errorContainer,
      content: Text(
        message,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onErrorContainer,
        ),
      ),
      leading: Icon(
        Icons.error_outline,
        color: Theme.of(context).colorScheme.error,
      ),
      actions: const [SizedBox.shrink()],
    );
  }
}
