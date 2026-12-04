/// Tests for TcpElm327DatasourceImpl against an in-process fake ELM327 server.
///
/// Covers: tcp_elm327_datasource_impl.dart
/// Verifies: FR-PROD-009, FR-PROD-010, AC-PROD-008 (loss of the adapter yields a
/// clear disconnected state).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/data/datasources/tcp_elm327_datasource_impl.dart';

import '../../support/fake_elm327_server.dart';

void main() {
  late FakeElm327Server server;
  late TcpElm327DatasourceImpl datasource;

  setUp(() async {
    server = await FakeElm327Server.start();
    datasource = TcpElm327DatasourceImpl(endpoint: server.endpoint);
  });

  tearDown(() async {
    datasource.dispose();
    await server.stop();
  });

  Future<String> ask(String command) async {
    final response = datasource.incomingData.first;
    await datasource.send(command);
    return response.timeout(const Duration(seconds: 5));
  }

  group('TcpEndpoint.parse', () {
    test('parses host and port', () {
      final endpoint = TcpEndpoint.parse(' 10.0.2.2:35000 ');
      expect(endpoint.host, '10.0.2.2');
      expect(endpoint.port, 35000);
      expect(endpoint.toString(), '10.0.2.2:35000');
    });

    test('rejects malformed endpoints', () {
      for (final bad in [
        '',
        'host',
        ':35000',
        'host:',
        'host:abc',
        'h:0',
        'h:70000',
      ]) {
        expect(
          () => TcpEndpoint.parse(bad),
          throwsFormatException,
          reason: bad,
        );
      }
    });
  });

  group('discovery and connection', () {
    test('discoverDevices returns the configured endpoint', () async {
      final devices = await datasource.discoverDevices().toList();
      expect(devices, hasLength(1));
      expect(devices.single.address, server.endpoint);
      expect(devices.single.isBonded, isTrue);
    });

    test('is disconnected initially', () {
      expect(datasource.isConnected, isFalse);
      expect(datasource.connectedAddress, '');
    });

    test('connect and disconnect update state and address', () async {
      await datasource.connect(server.endpoint);
      expect(datasource.isConnected, isTrue);
      expect(datasource.connectedAddress, server.endpoint);

      await datasource.disconnect();
      expect(datasource.isConnected, isFalse);
      expect(datasource.connectedAddress, '');
    });

    test('connect rejects a malformed address', () async {
      expect(() => datasource.connect('nonsense'), throwsFormatException);
    });

    test('connect fails when nothing is listening', () async {
      final port = server.port;
      await server.stop();
      expect(
        () => datasource.connect('127.0.0.1:$port'),
        throwsA(isA<SocketException>()),
      );
      expect(datasource.isConnected, isFalse);
    });

    test('reconnecting replaces the previous socket', () async {
      await datasource.connect(server.endpoint);
      await datasource.connect(server.endpoint);
      expect(datasource.isConnected, isTrue);
      expect(await ask('ATZ'), contains('ELM327'));
    });

    test('send throws StateError when not connected', () {
      expect(() => datasource.send('ATZ'), throwsStateError);
    });
  });

  group('ELM327 exchange', () {
    setUp(() => datasource.connect(server.endpoint));

    test(
      'terminates commands with CR and frames responses on the prompt',
      () async {
        expect(await ask('ATZ'), 'ELM327 v1.5');
        expect(await ask('ATE0'), 'OK');
        expect(server.received, ['ATZ', 'ATE0']);
      },
    );

    test('strips the SEARCHING banner from the first PID answer', () async {
      expect(await ask('010C'), '41 0C 0B F4');
      expect(await ask('010D'), '41 0D 00');
    });

    test('returns NO DATA for unsupported PIDs and ? for garbage', () async {
      expect(await ask('01FF'), 'NO DATA');
      expect(await ask('XYZ'), '?');
    });

    test('DTC responses keep the count byte', () async {
      expect(await ask('03'), '43 02 03 00 01 71');
      expect(await ask('07'), '47 01 04 20');
      expect(await ask('04'), '44');
    });

    test('sequential polling returns one response per command', () async {
      for (final pid in ['010C', '010D', '0105', '0111', '0110']) {
        final response = await ask(pid);
        expect(
          response.replaceAll(' ', ''),
          startsWith('41${pid.substring(2)}'),
        );
      }
    });
  });

  group('source loss', () {
    test('adapter dropping the link emits an error and disconnects', () async {
      await datasource.connect(server.endpoint);
      final errors = <Object>[];
      final seen = Completer<void>();
      datasource.incomingData.listen(
        (_) {},
        onError: (Object e) {
          errors.add(e);
          if (!seen.isCompleted) seen.complete();
        },
      );

      await ask('ATZ');
      await server.dropClients();
      await seen.future.timeout(const Duration(seconds: 5));

      expect(errors.single, isA<StateError>());
      expect(datasource.isConnected, isFalse);
      expect(datasource.connectedAddress, '');
    });

    test('intentional disconnect does not emit an error', () async {
      await datasource.connect(server.endpoint);
      final errors = <Object>[];
      datasource.incomingData.listen((_) {}, onError: errors.add);

      await datasource.disconnect();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(errors, isEmpty);
    });
  });
}
