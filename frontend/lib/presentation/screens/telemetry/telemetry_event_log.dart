/// Telemetry event log widget — continuous scrolling log of live readings.
///
/// Implements: FR-311 (live PID event stream)
/// Implements: FR-312 (auto-scroll with manual override)
library;

import 'package:flutter/material.dart';

import '../../providers/telemetry_providers.dart';

/// Displays telemetry readings as a continuous scrolling event log.
/// Auto-scrolls to newest entry; user can scroll back through history.
class TelemetryEventLog extends StatefulWidget {
  final List<TelemetryLogEntry> entries;

  const TelemetryEventLog({super.key, required this.entries});

  @override
  State<TelemetryEventLog> createState() => _TelemetryEventLogState();
}

class _TelemetryEventLogState extends State<TelemetryEventLog> {
  final ScrollController _scrollController = ScrollController();
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(TelemetryEventLog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_autoScroll && widget.entries.length > oldWidget.entries.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(
            _scrollController.position.maxScrollExtent,
          );
        }
      });
    }
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      final atBottom = _scrollController.offset >=
          _scrollController.position.maxScrollExtent - 50;
      if (atBottom != _autoScroll) {
        setState(() => _autoScroll = atBottom);
      }
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (!_autoScroll) _buildScrollToLatestBanner(),
        Expanded(child: _buildLogList()),
      ],
    );
  }

  Widget _buildScrollToLatestBanner() {
    return GestureDetector(
      onTap: () {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        setState(() => _autoScroll = true);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 4),
        color: Colors.blue.shade50,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.arrow_downward, size: 14, color: Colors.blue.shade700),
            const SizedBox(width: 4),
            Text(
              'Scroll to latest',
              style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogList() {
    return Container(
      color: Colors.grey.shade900,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        itemCount: widget.entries.length,
        itemBuilder: (context, index) {
          final entry = widget.entries[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Text(
              entry.formatted,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: _colorForPid(entry.pid),
                height: 1.4,
              ),
            ),
          );
        },
      ),
    );
  }

  /// Color-code different PIDs for readability in the log.
  Color _colorForPid(String pid) {
    return switch (pid) {
      '010C' => Colors.green.shade300, // RPM
      '010D' => Colors.cyan.shade300, // Speed
      '0105' => Colors.orange.shade300, // Coolant temp
      '0142' => Colors.yellow.shade300, // Battery voltage
      '010B' => Colors.purple.shade200, // Intake pressure
      '0111' => Colors.pink.shade200, // Throttle position
      _ => Colors.grey.shade300, // Other PIDs
    };
  }
}
