/// Tests for WebSocketElm327DatasourceImpl against an in-process WebSocket echo of an ELM327.
///
/// Covers: websocket_elm327_datasource_impl.dart
/// Verifies: FR-PROD-009, FR-PROD-010
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/data/datasources/websocket_elm327_datasource_impl.dart';

void main() {
  late HttpServer server;
  late WebSocketElm327DatasourceImpl datasource;
  final received = <String>[];

  setUp(() async {
    received.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((data) {
        final command = utf8.decode(data as List<int>).trim();
        received.add(command);
        socket.add(utf8.encode('$command\r41 0C 1A F8\r\r>'));
      });
    });
    datasource = WebSocketElm327DatasourceImpl(
      baseUri: Uri.parse('http://127.0.0.1:${server.port}/'),
      loader: (uri) async {
        expect(uri.path, '/simulators.json');
        return '[{"name":"lada-niva","path":"/simhub/lada-niva"}]';
      },
    );
  });

  tearDown(() async {
    datasource.dispose();
    await server.close(force: true);
  });

  test('lists each simulator with its ws URL', () async {
    final devices = await datasource.discoverDevices().toList();
    expect(devices.single.name, 'SimHub lada niva');
    expect(
      devices.single.address,
      'ws://127.0.0.1:${server.port}/simhub/lada-niva',
    );
  });

  test('uses wss behind https', () {
    final secure = WebSocketElm327DatasourceImpl(
      baseUri: Uri.parse('https://vlogger.example/'),
    );
    expect(
      secure.socketUri('/simhub/bmw-m140i').toString(),
      'wss://vlogger.example/simhub/bmw-m140i',
    );
    secure.dispose();
  });

  test('sends a command and receives the framed response', () async {
    await datasource.connect('ws://127.0.0.1:${server.port}/simhub/lada-niva');
    expect(datasource.isConnected, isTrue);
    final response = datasource.incomingData.first;
    await datasource.send('010C');
    expect(await response.timeout(const Duration(seconds: 5)), contains('41 0C'));
    expect(received, ['010C']);
    await datasource.disconnect();
    expect(datasource.isConnected, isFalse);
    expect(datasource.connectedAddress, '');
  });

  test('send without a connection fails', () {
    expect(() => datasource.send('ATZ'), throwsStateError);
  });
}
