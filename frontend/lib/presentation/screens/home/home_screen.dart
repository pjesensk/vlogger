import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/connection_state.dart';
import '../../providers/bluetooth_providers.dart';
import '../../providers/telemetry_providers.dart';
import '../connection/connection_screen.dart';
import '../diagnostics/diagnostics_screen.dart';
import '../sessions/sessions_screen.dart';
import '../settings/settings_screen.dart';
import '../telemetry/telemetry_screen.dart';

/// Home screen — main dashboard showing connection status and navigation.
///
/// Layout:
/// - Top: Vgate iCar Pro connection status card (tap → Connection screen)
/// - Grid: Diagnostics | Telemetry | Sessions | Settings
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  /// Explains why a feature card is disabled while no adapter is connected.
  /// The app itself works without any optional service (backend, sync).
  static const String _connectHint = 'Connect to the adapter to enable';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionState = ref.watch(connectionControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('VLogger'), centerTitle: true),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ConnectionStatusCard(
              state: connectionState,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ConnectionScreen()),
              ),
            ),
            const SizedBox(height: 24),
            Expanded(child: _buildFeatureGrid(context, connectionState)),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureGrid(BuildContext context, BtConnectionState state) {
    return GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      children: [
        _FeatureCard(
          icon: Icons.warning_amber,
          title: 'Diagnostics',
          subtitle: state == BtConnectionState.connected
              ? 'Read & clear DTCs'
              : _connectHint,
          enabled: state == BtConnectionState.connected,
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const DiagnosticsScreen())),
        ),
        _FeatureCard(
          icon: Icons.speed,
          title: 'Telemetry',
          subtitle: state == BtConnectionState.connected
              ? 'Live data & logging'
              : _connectHint,
          enabled: state == BtConnectionState.connected,
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const TelemetryScreen())),
        ),
        _FeatureCard(
          icon: Icons.history,
          title: 'Sessions',
          subtitle: 'Logged trip history',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const SessionsScreen())),
        ),
        _FeatureCard(
          icon: Icons.settings,
          title: 'Settings',
          subtitle: 'Backend & config',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
        ),
      ],
    );
  }
}

/// Connection status card shown at the top of the home screen.
/// Tapping navigates to the full connection management screen.
/// Shows connected device name and selected vehicle profile when connected.
class _ConnectionStatusCard extends ConsumerWidget {
  final BtConnectionState state;
  final VoidCallback onTap;

  const _ConnectionStatusCard({required this.state, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final device = ref.watch(connectedDeviceProvider);
    final profileFilename = ref.watch(selectedProfileFilenameProvider);
    final profileName = profileFilename
        .replaceAll('.yaml', '')
        .replaceAll('_', ' ');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _statusColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device != null ? device.name : 'Vgate iCar Pro',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _statusText,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: Colors.grey),
                    ),
                    if (state == BtConnectionState.connected &&
                        device != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Profile: $profileName',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.blue,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  Color get _statusColor {
    return switch (state) {
      BtConnectionState.disconnected => Colors.red,
      BtConnectionState.scanning => Colors.orange,
      BtConnectionState.connecting => Colors.orange,
      BtConnectionState.initializing => Colors.yellow,
      BtConnectionState.connected => Colors.green,
      BtConnectionState.reconnecting => Colors.orange,
    };
  }

  String get _statusText {
    return switch (state) {
      BtConnectionState.disconnected => 'Tap to connect',
      BtConnectionState.scanning => 'Scanning for devices...',
      BtConnectionState.connecting => 'Connecting...',
      BtConnectionState.initializing => 'Initializing adapter...',
      BtConnectionState.connected => 'Connected — Ready',
      BtConnectionState.reconnecting => 'Reconnecting...',
    };
  }
}

/// Feature navigation card for the home screen grid.
class _FeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 40,
                color: enabled
                    ? Theme.of(context).colorScheme.primary
                    : Colors.grey,
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: enabled ? null : Colors.grey,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
