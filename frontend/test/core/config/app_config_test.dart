/// Tests for AppConfig adapter-source selection.
///
/// Covers: app_config.dart
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/config/app_config.dart';

void main() {
  group('adapter source', () {
    test('defaults to BLE hardware without --dart-define', () {
      expect(AppConfig.adapterSource, 'ble');
      expect(AppConfig.useTcpAdapter, isFalse);
    });

    test('default TCP endpoint reaches the host from the Android emulator', () {
      expect(AppConfig.tcpAdapterEndpoint, '10.0.2.2:35000');
    });
  });
}
