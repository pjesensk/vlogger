/// Tests for VehicleProfileLoader — YAML vehicle profile parsing.
///
/// Covers: vehicle_profile_loader.dart
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/vehicle_profile_loader.dart';

const _bmwYaml = '''
vehicle:
  name: BMW M140i xDrive
  year: 2018
  protocol: ISO 15765-4 (CAN 11/500)

pids:
  standard:
    - pid: "0C"
      name: Engine RPM
      unit: rpm
      formula: "((A*256)+B)/4"
      min: 0
      max: 8000
    - pid: "0D"
      name: Vehicle Speed
      unit: km/h
      formula: "A"
      min: 0
      max: 255

  extended:
    - pid: "2F"
      name: Fuel Tank Level
      unit: "%"
      formula: "A*100/255"
      min: 0
      max: 100

logging:
  default_frequency_hz: 5
  max_frequency_hz: 10
''';

const _ladaYaml = '''
vehicle:
  name: Lada Niva 4x4

pids:
  standard:
    - pid: "05"
      name: Coolant Temperature
      unit: "degC"
      formula: "A-40"
      min: -40
      max: 215
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late VehicleProfileLoader loader;

  setUp(() {
    loader = VehicleProfileLoader();
    // Mock the asset bundle
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          final key = String.fromCharCodes(message!.buffer.asUint8List());
          if (key.contains('bmw_m140i.yaml')) {
            final bytes = utf8.encode(_bmwYaml);
            return ByteData.sublistView(
              Uint8List.fromList(bytes),
            ).buffer.asByteData();
          }
          if (key.contains('lada_niva.yaml')) {
            final bytes = utf8.encode(_ladaYaml);
            return ByteData.sublistView(
              Uint8List.fromList(bytes),
            ).buffer.asByteData();
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
    loader.clearCache();
  });

  test('loadProfile parses BMW profile correctly', () async {
    final profile = await loader.loadProfile('bmw_m140i.yaml');

    expect(profile.name, 'BMW M140i xDrive');
    expect(profile.year, 2018);
    expect(profile.protocol, 'ISO 15765-4 (CAN 11/500)');
    expect(profile.standardPids.length, 2);
    expect(profile.extendedPids.length, 1);
    expect(profile.standardPids[0].pid, '0C');
    expect(profile.standardPids[0].name, 'Engine RPM');
    expect(profile.standardPids[0].unit, 'rpm');
    expect(profile.standardPids[0].formula, '((A*256)+B)/4');
    expect(profile.standardPids[0].min, 0);
    expect(profile.standardPids[0].max, 8000);
    expect(profile.logging.defaultFrequencyHz, 5);
    expect(profile.logging.maxFrequencyHz, 10);
  });

  test('loadProfile caches results', () async {
    final profile1 = await loader.loadProfile('bmw_m140i.yaml');
    final profile2 = await loader.loadProfile('bmw_m140i.yaml');
    expect(identical(profile1, profile2), isTrue);
  });

  test('loadProfile parses Lada profile (minimal YAML)', () async {
    final profile = await loader.loadProfile('lada_niva.yaml');

    expect(profile.name, 'Lada Niva 4x4');
    expect(profile.year, isNull);
    expect(profile.protocol, 'auto'); // default
    expect(profile.standardPids.length, 1);
    expect(profile.extendedPids, isEmpty);
    // Default logging config
    expect(profile.logging.defaultFrequencyHz, 5);
    expect(profile.logging.maxFrequencyHz, 10);
  });

  test('loadAllProfiles loads multiple profiles', () async {
    final profiles = await loader.loadAllProfiles([
      'bmw_m140i.yaml',
      'lada_niva.yaml',
    ]);

    expect(profiles.length, 2);
    expect(profiles[0].name, contains('BMW'));
    expect(profiles[1].name, contains('Lada'));
  });

  test('clearCache removes cached profiles', () async {
    await loader.loadProfile('bmw_m140i.yaml');
    loader.clearCache();
    // Loads again from "asset" (mock)
    final profile = await loader.loadProfile('bmw_m140i.yaml');
    expect(profile.name, 'BMW M140i xDrive');
  });

  test(
    'listProfileFilenames lists only top-level YAML profiles, sorted',
    () async {
      final manifest = const StandardMessageCodec()
          .encodeMessage(<String, Object>{
            'assets/vehicle_profiles/lada_niva.yaml': <Object>[],
            'assets/vehicle_profiles/bmw_m140i.yaml': <Object>[],
            'assets/vehicle_profiles/README.md': <Object>[],
            'assets/vehicle_profiles/nested/other.yaml': <Object>[],
            'assets/other/unrelated.yaml': <Object>[],
          });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', (message) async {
            final key = String.fromCharCodes(message!.buffer.asUint8List());
            return key == 'AssetManifest.bin' ? manifest : null;
          });

      final names = await VehicleProfileLoader().listProfileFilenames();

      expect(names, ['bmw_m140i.yaml', 'lada_niva.yaml']);
    },
  );
}
