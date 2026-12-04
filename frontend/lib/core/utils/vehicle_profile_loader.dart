/// Vehicle profile loader — reads YAML vehicle configurations from assets.
///
/// Implements: FR-302 (configurable PID sets per vehicle profile)
/// Implements: NFR-11 (PID sets configurable without code changes)
/// Implements: NFR-12 (new vehicle profiles addable via configuration)
library;

import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:yaml/yaml.dart';

import '../../domain/entities/vehicle_profile.dart';

/// Loads vehicle profiles from YAML assets at runtime.
class VehicleProfileLoader {
  /// Cache of loaded profiles.
  final Map<String, VehicleProfile> _cache = {};

  /// Load a specific vehicle profile by asset filename (without path).
  ///
  /// Example: `loadProfile('bmw_m140i.yaml')`
  Future<VehicleProfile> loadProfile(String filename) async {
    if (_cache.containsKey(filename)) {
      return _cache[filename]!;
    }

    final yamlString = await rootBundle.loadString('$assetDirectory$filename');
    final doc = loadYaml(yamlString) as YamlMap;

    final profile = _parseProfile(doc);
    _cache[filename] = profile;
    return profile;
  }

  /// Asset directory holding the vehicle profile YAML files.
  static const String assetDirectory = 'assets/vehicle_profiles/';

  /// Lists the profile filenames bundled under [assetDirectory], sorted.
  ///
  /// Discovery from the asset manifest means a new vehicle is added by dropping
  /// a YAML file into the directory (NFR-12); no Dart change is needed.
  Future<List<String>> listProfileFilenames() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final names =
        manifest
            .listAssets()
            .where((a) => a.startsWith(assetDirectory) && a.endsWith('.yaml'))
            .map((a) => a.substring(assetDirectory.length))
            .where((name) => !name.contains('/'))
            .toList()
          ..sort();
    return names;
  }

  /// Load all vehicle profiles from the assets directory.
  ///
  /// Note: Asset manifest must list files under assets/vehicle_profiles/
  Future<List<VehicleProfile>> loadAllProfiles(
    List<String> profileFilenames,
  ) async {
    final profiles = <VehicleProfile>[];
    for (final filename in profileFilenames) {
      profiles.add(await loadProfile(filename));
    }
    return profiles;
  }

  /// Parse a YAML document into a [VehicleProfile].
  VehicleProfile _parseProfile(YamlMap doc) {
    final vehicle = doc['vehicle'] as YamlMap;
    final pids = doc['pids'] as YamlMap;
    final logging = doc['logging'] as YamlMap?;

    final standardPids = _parsePidList(pids['standard'] as YamlList?);
    final extendedPids = _parsePidList(pids['extended'] as YamlList?);

    return VehicleProfile(
      name: vehicle['name'] as String,
      year: vehicle['year'] as int?,
      protocol: (vehicle['protocol'] as String?) ?? 'auto',
      standardPids: standardPids,
      extendedPids: extendedPids,
      logging: LoggingConfig(
        defaultFrequencyHz: (logging?['default_frequency_hz'] as int?) ?? 5,
        maxFrequencyHz: (logging?['max_frequency_hz'] as int?) ?? 10,
      ),
    );
  }

  /// Parse a YAML list of PID definitions.
  List<PidDefinition> _parsePidList(YamlList? pidList) {
    if (pidList == null) return [];

    return pidList.map((item) {
      final map = item as YamlMap;
      return PidDefinition(
        pid: map['pid'] as String,
        name: map['name'] as String,
        unit: map['unit'] as String,
        formula: map['formula'] as String,
        min: (map['min'] as num?)?.toDouble() ?? 0,
        max: (map['max'] as num?)?.toDouble() ?? 255,
      );
    }).toList();
  }

  /// Clear the cache (useful for testing or hot-reload).
  void clearCache() => _cache.clear();
}
