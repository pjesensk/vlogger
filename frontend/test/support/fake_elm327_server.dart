/// Test double: an in-process ELM327 adapter listening on a loopback TCP port.
///
/// Replaces the removed embedded runtime simulator (T-PROD-117). It speaks the
/// same wire format as the SimHub engine (`simhub/engine`): commands end in `\r`,
/// responses end in `\r\r>`, the first data answer is preceded by `SEARCHING...`,
/// and DTC answers carry the count byte (`43 02 ...`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class FakeElm327Server {
  final ServerSocket _server;
  final List<Socket> _clients = [];
  final List<String> received = [];
  bool _searched = false;

  /// Extra canned responses (command → response text without framing).
  final Map<String, String> overrides;

  FakeElm327Server._(this._server, this.overrides);

  static Future<FakeElm327Server> start({
    Map<String, String> overrides = const {},
  }) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final fake = FakeElm327Server._(server, overrides);
    server.listen(fake._onClient);
    return fake;
  }

  int get port => _server.port;
  String get endpoint => '127.0.0.1:$port';
  int get clientCount => _clients.length;

  /// Drops every connected client, as if the adapter lost power.
  Future<void> dropClients() async {
    for (final client in List<Socket>.of(_clients)) {
      client.destroy();
    }
    _clients.clear();
  }

  Future<void> stop() async {
    await dropClients();
    await _server.close();
  }

  void _onClient(Socket client) {
    _clients.add(client);
    final buffer = StringBuffer();
    client.listen(
      (bytes) {
        buffer.write(utf8.decode(bytes));
        var text = buffer.toString();
        int cr;
        while ((cr = text.indexOf('\r')) >= 0) {
          final command = text.substring(0, cr).trim().toUpperCase();
          text = text.substring(cr + 1);
          if (command.isNotEmpty) {
            received.add(command);
            client.write(_frame(command));
          }
        }
        buffer
          ..clear()
          ..write(text);
      },
      onDone: () => _clients.remove(client),
      onError: (Object _) => _clients.remove(client),
    );
  }

  String _frame(String command) {
    final body = overrides[command] ?? _answer(command);
    if (body == '?' || command == 'ATZ') return '$body\r\n\r\n>';
    if (command.startsWith('01') && body.startsWith('41') && !_searched) {
      _searched = true;
      return 'SEARCHING...\r$body\r\r>';
    }
    return '$body\r\r>';
  }

  String _answer(String command) {
    switch (command) {
      case 'ATZ':
        return 'ELM327 v1.5';
      case '010C':
        return '41 0C 0B F4';
      case '010D':
        return '41 0D 00';
      case '0105':
        return '41 05 7B';
      case '0111':
        return '41 11 33';
      case '0110':
        return '41 10 01 F4';
      case '03':
        return '43 02 03 00 01 71';
      case '07':
        return '47 01 04 20';
      case '04':
        return '44';
    }
    if (command.startsWith('AT')) return 'OK';
    if (command.startsWith('01') || command.startsWith('22')) return 'NO DATA';
    return '?';
  }
}
