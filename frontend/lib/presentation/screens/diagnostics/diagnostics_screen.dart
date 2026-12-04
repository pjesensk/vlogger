import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/dtc.dart';
import '../../providers/diagnostics_providers.dart';
import 'diagnostics_widgets.dart';

/// Diagnostics screen — displays DTCs and allows read/clear operations.
///
/// Design considerations (NFR-08):
/// - Large touch targets for in-vehicle use
/// - Clear category badges (color-coded)
/// - Prominent warning before clearing DTCs
///
/// Verifies: FR-201, FR-202, FR-203, FR-204, FR-205, FR-206
class DiagnosticsScreen extends ConsumerWidget {
  const DiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diagnosticsState = ref.watch(diagnosticsControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnostics'),
        centerTitle: true,
        actions: [
          // Event log button
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Event Log',
            onPressed: () => _showEventLog(context, diagnosticsState.eventLog),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- Summary Card ---
            _DtcSummaryCard(state: diagnosticsState),
            const SizedBox(height: 16),

            // --- Error Banner ---
            if (diagnosticsState.error != null) ...[
              DiagnosticsErrorBanner(message: diagnosticsState.error!),
              const SizedBox(height: 16),
            ],

            // --- Action Buttons ---
            _ActionButtons(state: diagnosticsState),
            const SizedBox(height: 24),

            // --- DTC List ---
            Expanded(
              child: diagnosticsState.allDtcs.isEmpty
                  ? _EmptyState(
                      isLoading: diagnosticsState.isLoading,
                      hasScanned: diagnosticsState.hasScanned,
                    )
                  : _DtcList(dtcs: diagnosticsState.allDtcs),
            ),
          ],
        ),
      ),
    );
  }

  void _showEventLog(BuildContext context, List<DtcEvent> events) {
    showModalBottomSheet(
      context: context,
      builder: (_) => EventLogSheet(events: events),
    );
  }
}

/// Summary card showing DTC count by category.
class _DtcSummaryCard extends StatelessWidget {
  final DiagnosticsState state;

  const _DtcSummaryCard({required this.state});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  state.totalCount > 0
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_outline,
                  size: 28,
                  color: state.totalCount > 0 ? Colors.amber : Colors.green,
                ),
                const SizedBox(width: 12),
                Text(
                  state.totalCount > 0
                      ? '${state.totalCount} DTC${state.totalCount == 1 ? '' : 's'} found'
                      : 'No DTCs detected',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            if (state.totalCount > 0) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (state.storedDtcs.isNotEmpty)
                    _CountBadge(
                      label: '${state.storedDtcs.length} Stored',
                      color: Colors.red,
                    ),
                  if (state.pendingDtcs.isNotEmpty)
                    _CountBadge(
                      label: '${state.pendingDtcs.length} Pending',
                      color: Colors.orange,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Count badge chip.
class _CountBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _CountBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      backgroundColor: color.withOpacity(0.2),
      side: BorderSide(color: color.withOpacity(0.5)),
      padding: EdgeInsets.zero,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

/// Action buttons (Read / Clear DTCs).
class _ActionButtons extends ConsumerWidget {
  final DiagnosticsState state;

  const _ActionButtons({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(diagnosticsControllerProvider.notifier);

    return Row(
      children: [
        // Read DTCs button
        Expanded(
          child: SizedBox(
            height: 56, // Large touch target (NFR-08)
            child: FilledButton.icon(
              onPressed: state.isLoading
                  ? null
                  : () => controller.readAllDtcs(),
              icon: const Icon(Icons.search),
              label: const Text('Read DTCs'),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Clear DTCs button — only enabled when DTCs are present
        Expanded(
          child: SizedBox(
            height: 56, // Large touch target (NFR-08)
            child: OutlinedButton.icon(
              onPressed: state.isLoading || state.totalCount == 0
                  ? null
                  : () => _confirmClearDtcs(context, controller),
              icon: const Icon(Icons.delete_forever),
              label: const Text('Clear DTCs'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: state.totalCount > 0
                    ? const BorderSide(color: Colors.red)
                    : null,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Shows a confirmation dialog before clearing DTCs.
  ///
  /// Verifies: FR-206 (user confirmation required before erase)
  Future<void> _confirmClearDtcs(
    BuildContext context,
    DiagnosticsController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.red,
          size: 48,
        ),
        title: const Text('Clear All DTCs?'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This will erase all Diagnostic Trouble Codes from the vehicle ECU.',
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 12),
            Text('⚠️ Warning:', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('• This action cannot be undone'),
            Text('• Readiness monitors will be reset'),
            Text('• Vehicle may need to complete drive cycle'),
            Text('• May affect emissions testing readiness'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clear DTCs'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await controller.clearAllDtcs();
    }
  }
}

/// Empty state placeholder — shows different content based on scan state.
///
/// Verifies: FR-208 (explicit "No DTCs found" after scan returns 0 codes)
class _EmptyState extends StatelessWidget {
  final bool isLoading;
  final bool hasScanned;

  const _EmptyState({required this.isLoading, required this.hasScanned});

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Reading DTCs from vehicle...'),
          ],
        ),
      );
    }

    // After scan completed with 0 DTCs — show clear success message (FR-208)
    if (hasScanned) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle, size: 80, color: Colors.green.shade400),
            const SizedBox(height: 16),
            Text(
              'No DTCs Found — Vehicle OK',
              style: TextStyle(
                color: Colors.green.shade700,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Scan completed successfully.\nNo stored or pending fault codes detected.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
          ],
        ),
      );
    }

    // Initial state — not yet scanned
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.car_repair, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'Tap "Read DTCs" to scan for fault codes',
            style: TextStyle(color: Colors.grey, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

/// List of DTC items with category badges.
class _DtcList extends StatelessWidget {
  final List<Dtc> dtcs;

  const _DtcList({required this.dtcs});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: dtcs.length,
      itemBuilder: (context, index) => _DtcListTile(dtc: dtcs[index]),
    );
  }
}

/// Individual DTC list tile with category badge and description.
///
/// Verifies: FR-203, FR-204
class _DtcListTile extends StatelessWidget {
  final Dtc dtc;

  const _DtcListTile({required this.dtc});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8, // Large touch target
        ),
        leading: _CategoryBadge(category: dtc.category),
        title: Row(
          children: [
            Text(
              dtc.code,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                fontSize: 18,
              ),
            ),
            const SizedBox(width: 8),
            if (dtc.status == DtcStatus.pending)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.orange.withOpacity(0.5)),
                ),
                child: const Text(
                  'PENDING',
                  style: TextStyle(fontSize: 10, color: Colors.orange),
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            dtc.description ?? 'Unknown code — no description available',
            style: TextStyle(
              color: dtc.description != null ? null : Colors.grey,
              fontStyle: dtc.description != null ? null : FontStyle.italic,
            ),
          ),
        ),
      ),
    );
  }
}

/// Category badge (P/B/C/U) with color coding.
///
/// Verifies: FR-204 (categorize by system)
class _CategoryBadge extends StatelessWidget {
  final DtcCategory category;

  const _CategoryBadge({required this.category});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: _color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _color),
      ),
      child: Center(
        child: Text(
          category.prefix,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: _color,
          ),
        ),
      ),
    );
  }

  Color get _color {
    return switch (category) {
      DtcCategory.powertrain => Colors.red,
      DtcCategory.body => Colors.blue,
      DtcCategory.chassis => Colors.purple,
      DtcCategory.network => Colors.teal,
    };
  }
}
