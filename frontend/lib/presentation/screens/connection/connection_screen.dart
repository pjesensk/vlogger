import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/connection_state.dart';
import '../../providers/bluetooth_providers.dart';
import '../../providers/telemetry_providers.dart';

/// Connection screen — allows user to scan, connect, and disconnect
/// from Vgate iCar Pro BLE devices.
///
/// Design considerations (NFR-08):
/// - Large touch targets for in-vehicle use
/// - Clear status indicators visible at a glance
/// - Minimal interaction required
///
/// Verifies: FR-101, FR-104, FR-105
class ConnectionScreen extends ConsumerWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionState = ref.watch(connectionControllerProvider);
    final devices = ref.watch(discoveredDevicesProvider);
    final error = ref.watch(connectionErrorProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Connection'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- Status Card ---
            _StatusCard(state: connectionState),
            const SizedBox(height: 16),

            // --- Error Banner ---
            if (error != null) ...[
              _ErrorBanner(message: error),
              const SizedBox(height: 16),
            ],

            // --- Action Buttons ---
            _ActionButtons(state: connectionState),
            const SizedBox(height: 24),

            // --- Device List ---
            if (devices.isNotEmpty) ...[
              Text(
                'Discovered Devices',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _DeviceList(
                  devices: devices,
                  connectionState: connectionState,
                ),
              ),
            ] else
              const Expanded(
                child: Center(
                  child: Text(
                    'Tap "Scan" to discover ELM327 devices',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Displays the current connection state with a colored indicator.
class _StatusCard extends StatelessWidget {
  final BtConnectionState state;

  const _StatusCard({required this.state});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Row(
          children: [
            // Animated status dot
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _statusColor,
              ),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Status',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey,
                      ),
                ),
                Text(
                  _statusText,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const Spacer(),
            if (_isLoading)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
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
      BtConnectionState.disconnected => 'Disconnected',
      BtConnectionState.scanning => 'Scanning...',
      BtConnectionState.connecting => 'Connecting...',
      BtConnectionState.initializing => 'Initializing ELM327...',
      BtConnectionState.connected => 'Connected',
      BtConnectionState.reconnecting => 'Reconnecting...',
    };
  }

  bool get _isLoading {
    return state == BtConnectionState.scanning ||
        state == BtConnectionState.connecting ||
        state == BtConnectionState.initializing ||
        state == BtConnectionState.reconnecting;
  }
}

/// Action buttons (Scan / Disconnect) based on current state.
class _ActionButtons extends ConsumerWidget {
  final BtConnectionState state;

  const _ActionButtons({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(connectionControllerProvider.notifier);

    return Row(
      children: [
        // Scan button — available when disconnected
        Expanded(
          child: SizedBox(
            height: 56, // Large touch target (NFR-08)
            child: FilledButton.icon(
              onPressed: _canScan ? () => controller.scanForDevices() : null,
              icon: const Icon(Icons.bluetooth_searching),
              label: const Text('Scan'),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Disconnect button — available when connected or reconnecting
        Expanded(
          child: SizedBox(
            height: 56, // Large touch target (NFR-08)
            child: OutlinedButton.icon(
              onPressed:
                  _canDisconnect ? () => controller.disconnect() : null,
              icon: const Icon(Icons.bluetooth_disabled),
              label: const Text('Disconnect'),
            ),
          ),
        ),
      ],
    );
  }

  bool get _canScan {
    return state == BtConnectionState.disconnected;
  }

  bool get _canDisconnect {
    return state == BtConnectionState.connected ||
        state == BtConnectionState.reconnecting;
  }
}

/// List of discovered Bluetooth devices.
/// Tapping a device shows a profile picker, then initiates connection.
class _DeviceList extends ConsumerWidget {
  final List<({String name, String address})> devices;
  final BtConnectionState connectionState;

  const _DeviceList({
    required this.devices,
    required this.connectionState,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView.builder(
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index];
        return _DeviceListTile(
          name: device.name,
          address: device.address,
          enabled: connectionState == BtConnectionState.disconnected,
          onTap: () => _showProfilePickerAndConnect(
            context,
            ref,
            device,
          ),
        );
      },
    );
  }

  /// Show a dialog to pick a vehicle profile, then connect to the device.
  Future<void> _showProfilePickerAndConnect(
    BuildContext context,
    WidgetRef ref,
    ({String name, String address}) device,
  ) async {
    final profiles = ref.read(availableProfilesProvider);

    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Select Vehicle Profile\nfor "${device.name}"'),
        children: profiles.map((filename) {
          final displayName =
              filename.replaceAll('.yaml', '').replaceAll('_', ' ');
          return SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(filename),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.directions_car, size: 28),
                  const SizedBox(width: 12),
                  Text(
                    displayName,
                    style: const TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );

    if (selected == null) return; // User cancelled

    // Set the profile and connect
    ref.read(selectedProfileFilenameProvider.notifier).state = selected;
    ref.read(connectedDeviceProvider.notifier).state = device;
    ref.read(connectionControllerProvider.notifier).connectToDevice(
          device.address,
        );
  }
}

/// Individual device tile in the discovered devices list.
class _DeviceListTile extends StatelessWidget {
  final String name;
  final String address;
  final bool enabled;
  final VoidCallback onTap;

  const _DeviceListTile({
    required this.name,
    required this.address,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8, // Larger touch target
        ),
        leading: const Icon(Icons.bluetooth, size: 32),
        title: Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(address),
        trailing: enabled
            ? const Icon(Icons.chevron_right)
            : const SizedBox.shrink(),
        enabled: enabled,
        onTap: enabled ? onTap : null,
      ),
    );
  }
}

/// Error banner shown when a Bluetooth operation fails.
class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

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
