import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/config/app_config.dart';
import '../../core/utils/elm_response_framer.dart';
import 'bluetooth_datasource.dart';

/// Opens the transport socket; replaceable in tests.
typedef TcpSocketConnector =
    Future<Socket> Function(String host, int port, {Duration? timeout});

/// A parsed `host:port` adapter endpoint.
class TcpEndpoint {
  final String host;
  final int port;

  const TcpEndpoint(this.host, this.port);

  /// Parses `host:port`; throws [FormatException] for anything else.
  factory TcpEndpoint.parse(String value) {
    final text = value.trim();
    final split = text.lastIndexOf(':');
    if (split <= 0 || split == text.length - 1) {
      throw FormatException('Expected host:port', value);
    }
    final port = int.tryParse(text.substring(split + 1));
    if (port == null || port < 1 || port > 65535) {
      throw FormatException('Invalid TCP port', value);
    }
    return TcpEndpoint(text.substring(0, split), port);
  }

  @override
  String toString() => '$host:$port';
}

/// [BluetoothDatasource] that speaks the ELM327 text protocol over a TCP socket.
///
/// The target is either a Wi-Fi ELM327 adapter or the SimHub simulator
/// (`simhub/`, ELM327 bridge on port 35000). Command framing (`\r`-terminated
/// commands, `>`-terminated responses) and response cleanup are shared with the
/// BLE datasource through [ElmResponseFramer], so the repository has a single
/// acquisition path for physical and simulated adapters.
///
/// Raw TCP is unauthenticated plaintext: it is only selected in non-release
/// builds (see `AppConfig.useTcpAdapter`) and is a development path.
///
/// Verifies: FR-PROD-009, FR-PROD-010
class TcpElm327DatasourceImpl implements BluetoothDatasource {
  /// Configured `host:port`, returned by [discoverDevices].
  final String endpoint;

  final Duration connectTimeout;
  final TcpSocketConnector _connector;

  final StreamController<String> _incomingController =
      StreamController<String>.broadcast();
  final ElmResponseFramer _framer = ElmResponseFramer();

  Socket? _socket;
  StreamSubscription<List<int>>? _subscription;
  String _connectedAddress = '';

  TcpElm327DatasourceImpl({
    required this.endpoint,
    TcpSocketConnector? connector,
    this.connectTimeout = const Duration(
      seconds: AppConfig.btConnectionTimeoutSec,
    ),
  }) : _connector = connector ?? Socket.connect;

  /// A TCP adapter is configured, not scanned for: emits the configured endpoint.
  @override
  Stream<BluetoothDeviceInfo> discoverDevices() async* {
    yield BluetoothDeviceInfo(
      name: 'ELM327 TCP adapter',
      address: endpoint,
      isBonded: true,
    );
  }

  @override
  Future<void> connect(String address) async {
    final target = TcpEndpoint.parse(address);
    await _cleanup();

    final socket = await _connector(
      target.host,
      target.port,
      timeout: connectTimeout,
    );
    socket.setOption(SocketOption.tcpNoDelay, true);
    _socket = socket;
    _connectedAddress = target.toString();
    _subscription = socket.listen(
      _onData,
      onError: (Object error) => _onLost(socket, error),
      onDone: () => _onLost(socket, null),
      cancelOnError: true,
    );
  }

  @override
  Future<void> disconnect() => _cleanup();

  @override
  Future<void> send(String data) async {
    final socket = _socket;
    if (socket == null) {
      throw StateError('Not connected to any TCP adapter');
    }

    // Discard stale partial data from a timed-out or interrupted command.
    _framer.clear();
    socket.add(utf8.encode('$data\r'));
    await socket.flush();
  }

  @override
  Stream<String> get incomingData => _incomingController.stream;

  @override
  bool get isConnected => _socket != null;

  @override
  String get connectedAddress => _connectedAddress;

  void _onData(List<int> data) {
    for (final response in _framer.add(
      utf8.decode(data, allowMalformed: true),
    )) {
      _incomingController.add(response);
    }
  }

  /// The peer closed or the socket failed while we were still connected.
  void _onLost(Socket socket, Object? error) {
    if (!identical(socket, _socket)) return; // intentional disconnect
    _cleanup();
    _incomingController.addError(
      StateError('TCP connection lost${error == null ? '' : ': $error'}'),
    );
  }

  Future<void> _cleanup() async {
    final socket = _socket;
    final subscription = _subscription;
    _socket = null;
    _subscription = null;
    _connectedAddress = '';
    _framer.clear();
    await subscription?.cancel();
    socket?.destroy();
  }

  /// Releases the socket and closes [incomingData].
  void dispose() {
    _cleanup();
    _incomingController.close();
  }
}
