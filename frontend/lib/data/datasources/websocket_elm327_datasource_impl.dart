import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/elm_response_framer.dart';
import 'bluetooth_datasource.dart';

/// Opens the WebSocket; replaceable in tests.
typedef WebSocketConnector = WebSocketChannel Function(Uri uri);

/// Fetches the simulator list (JSON text); replaceable in tests.
typedef SimulatorListLoader = Future<String> Function(Uri uri);

/// [BluetoothDatasource] for the web build: ELM327 text protocol over a WebSocket.
///
/// A browser cannot open a TCP socket, so the web deployment (sdlc-gitops
/// `charts/vlogger`) bridges `ws(s)://<web host>/simhub/<name>` to the SimHub
/// simulator of that name and lists them in `/simulators.json`
/// (`[{"name": "lada-niva", "path": "/simhub/lada-niva"}, ...]`). Each simulator
/// is offered as a device. Framing is shared with the other transports through
/// [ElmResponseFramer].
///
/// Verifies: FR-PROD-009, FR-PROD-010
class WebSocketElm327DatasourceImpl implements BluetoothDatasource {
  /// Base the relative `/simulators.json` and simulator paths resolve against.
  final Uri baseUri;

  final Duration connectTimeout;
  final WebSocketConnector _connector;
  final SimulatorListLoader _loader;

  final StreamController<String> _incomingController =
      StreamController<String>.broadcast();
  final ElmResponseFramer _framer = ElmResponseFramer();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  String _connectedAddress = '';

  WebSocketElm327DatasourceImpl({
    required this.baseUri,
    WebSocketConnector? connector,
    SimulatorListLoader? loader,
    this.connectTimeout = const Duration(
      seconds: AppConfig.btConnectionTimeoutSec,
    ),
  }) : _connector = connector ?? WebSocketChannel.connect,
       _loader = loader ?? _httpGet;

  static Future<String> _httpGet(Uri uri) async {
    final response = await http.get(uri);
    if (response.statusCode != 200) {
      throw StateError('GET $uri failed: ${response.statusCode}');
    }
    return response.body;
  }

  /// `ws(s)://` URI of a simulator [path] on the host serving the app.
  Uri socketUri(String path) {
    final target = baseUri.resolve(path);
    return target.replace(scheme: target.scheme == 'https' ? 'wss' : 'ws');
  }

  /// One device per simulator in `/simulators.json`; the address is its WebSocket URL.
  @override
  Stream<BluetoothDeviceInfo> discoverDevices() async* {
    final body = await _loader(baseUri.resolve('/simulators.json'));
    for (final item in jsonDecode(body) as List<dynamic>) {
      final entry = item as Map<String, dynamic>;
      final name = entry['name'] as String;
      final path = entry['path'] as String;
      yield BluetoothDeviceInfo(
        name: 'SimHub ${name.replaceAll('-', ' ')}',
        address: socketUri(path).toString(),
        isBonded: true,
      );
    }
  }

  @override
  Future<void> connect(String address) async {
    await _cleanup();
    final channel = _connector(Uri.parse(address));
    await channel.ready.timeout(connectTimeout);
    _channel = channel;
    _connectedAddress = address;
    _subscription = channel.stream.listen(
      _onData,
      onError: (Object error) => _onLost(channel, error),
      onDone: () => _onLost(channel, null),
      cancelOnError: true,
    );
  }

  @override
  Future<void> disconnect() => _cleanup();

  @override
  Future<void> send(String data) async {
    final channel = _channel;
    if (channel == null) {
      throw StateError('Not connected to any WebSocket adapter');
    }
    // Discard stale partial data from a timed-out or interrupted command.
    _framer.clear();
    channel.sink.add(utf8.encode('$data\r'));
  }

  @override
  Stream<String> get incomingData => _incomingController.stream;

  @override
  bool get isConnected => _channel != null;

  @override
  String get connectedAddress => _connectedAddress;

  void _onData(dynamic data) {
    final text = data is String
        ? data
        : utf8.decode(data as List<int>, allowMalformed: true);
    for (final response in _framer.add(text)) {
      _incomingController.add(response);
    }
  }

  /// The peer closed or the socket failed while we were still connected.
  void _onLost(WebSocketChannel channel, Object? error) {
    if (!identical(channel, _channel)) return; // intentional disconnect
    _cleanup();
    _incomingController.addError(
      StateError('WebSocket connection lost${error == null ? '' : ': $error'}'),
    );
  }

  Future<void> _cleanup() async {
    final channel = _channel;
    final subscription = _subscription;
    _channel = null;
    _subscription = null;
    _connectedAddress = '';
    _framer.clear();
    await subscription?.cancel();
    await channel?.sink.close();
  }

  /// Releases the socket and closes [incomingData].
  void dispose() {
    _cleanup();
    _incomingController.close();
  }
}
