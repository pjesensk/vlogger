/// Settings screen — configure backend endpoint and app preferences.
///
/// Implements: FR-505 (backend endpoint configuration)
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../providers/telemetry_providers.dart';

/// Settings screen allowing runtime configuration of InfluxDB backend endpoint.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _urlController;
  late TextEditingController _orgController;
  late TextEditingController _bucketController;
  late TextEditingController _tokenController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: ref.read(influxDbUrlProvider));
    _orgController = TextEditingController(text: ref.read(influxDbOrgProvider));
    _bucketController = TextEditingController(
      text: ref.read(influxDbBucketProvider),
    );
    _tokenController = TextEditingController(
      text: ref.read(influxDbTokenProvider),
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    _orgController.dispose();
    _bucketController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uploadState = ref.watch(uploadControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ..._buildBackendSection(context),
          const SizedBox(height: 32),
          ..._buildStatusSection(context, uploadState),
          const SizedBox(height: 32),
          ..._buildAppInfoSection(context),
        ],
      ),
    );
  }

  List<Widget> _buildBackendSection(BuildContext context) {
    return [
      Text(
        'Backend (InfluxDB)',
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      Text(
        'Configure the InfluxDB endpoint for telemetry upload.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: Colors.grey),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _urlController,
        decoration: const InputDecoration(
          labelText: 'InfluxDB URL',
          hintText: 'http://localhost:8086',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.link),
        ),
        keyboardType: TextInputType.url,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _orgController,
        decoration: const InputDecoration(
          labelText: 'Organization',
          hintText: 'vlogger',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.business),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _bucketController,
        decoration: const InputDecoration(
          labelText: 'Bucket',
          hintText: 'telemetry',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.storage),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _tokenController,
        decoration: const InputDecoration(
          labelText: 'Auth Token',
          hintText: 'vlogger-dev-token',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.key),
        ),
        obscureText: true,
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: _saveSettings,
        icon: const Icon(Icons.save),
        label: const Text('Save & Apply'),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _testConnection,
        icon: const Icon(Icons.wifi_find),
        label: const Text('Test Connection'),
      ),
    ];
  }

  List<Widget> _buildStatusSection(
    BuildContext context,
    UploadState uploadState,
  ) {
    final widgets = <Widget>[];
    if (uploadState.lastUploadTime != null) {
      widgets.addAll([
        const Divider(),
        const SizedBox(height: 12),
        Text(
          'Last Upload',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ListTile(
          leading: const Icon(Icons.check_circle, color: Colors.green),
          title: Text('${uploadState.lastUploadCount} readings uploaded'),
          subtitle: Text('${uploadState.lastUploadTime!.toLocal()}'),
        ),
      ]);
    }
    if (uploadState.error != null) {
      widgets.addAll([
        const Divider(),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Icons.error, color: Colors.red),
          title: const Text('Last Upload Error'),
          subtitle: Text(uploadState.error!),
        ),
      ]);
    }
    return widgets;
  }

  List<Widget> _buildAppInfoSection(BuildContext context) {
    return [
      const Divider(),
      const SizedBox(height: 12),
      Text(
        'App Info',
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      const ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('VLogger'),
        subtitle: Text('v0.1.0 — Automotive Telemetry Logger'),
      ),
      ListTile(
        leading: const Icon(Icons.developer_mode),
        title: const Text('Adapter Source'),
        subtitle: Text(
          AppConfig.useTcpAdapter
              ? 'TCP ${AppConfig.tcpAdapterEndpoint} (development)'
              : 'Bluetooth LE',
        ),
      ),
      ListTile(
        leading: const Icon(Icons.cloud_outlined),
        title: const Text('Backend'),
        subtitle: Text(
          ref.read(influxDbUrlProvider).contains('localhost')
              ? 'Development (localhost)'
              : 'Production',
        ),
      ),
    ];
  }

  void _saveSettings() {
    // Update all providers — this triggers InfluxDbUploader recreation
    ref.read(influxDbUrlProvider.notifier).state = _urlController.text.trim();
    ref.read(influxDbOrgProvider.notifier).state = _orgController.text.trim();
    ref.read(influxDbBucketProvider.notifier).state = _bucketController.text
        .trim();
    ref.read(influxDbTokenProvider.notifier).state = _tokenController.text
        .trim();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Settings saved — uploader reconfigured'),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _testConnection() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a URL first'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Save first so the uploader uses the new settings
    _saveSettings();

    // Try a health check to the InfluxDB /health endpoint
    try {
      final uri = Uri.parse('$url/health');
      final client = await HttpClient().getUrl(uri);
      final response = await client.close();
      final statusCode = response.statusCode;
      await response.drain<void>();

      if (mounted) {
        final success = statusCode >= 200 && statusCode < 300;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? '✓ Connected to InfluxDB (HTTP $statusCode)'
                  : '✗ InfluxDB responded with HTTP $statusCode',
            ),
            backgroundColor: success ? Colors.green : Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✗ Connection failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
