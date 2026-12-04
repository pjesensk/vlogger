import 'dart:async';

import 'package:fpdart/fpdart.dart';

import '../../core/config/app_config.dart';
import '../../core/constants/elm327_commands.dart';
import '../../core/errors/failures.dart';
import '../../core/utils/elm327_parser.dart';
import '../../domain/entities/connection_state.dart';
import '../../domain/repositories/bluetooth_repository.dart';
import '../datasources/bluetooth_datasource.dart';

/// Concrete implementation of [BluetoothRepository].
///
/// Owns the connection state machine and orchestrates:
/// - Device discovery (A.3)
/// - SPP connection + ELM327 initialization (A.4, A.5)
/// - Auto-reconnect with exponential backoff (A.6)
/// - Manual disconnect (A.7)
///
/// Verifies: FR-101, FR-102, FR-103, FR-104, FR-105
class BluetoothRepositoryImpl implements BluetoothRepository {
  final BluetoothDatasource _datasource;

  /// Current connection state, exposed as a stream.
  final StreamController<BtConnectionState> _stateController =
      StreamController<BtConnectionState>.broadcast();

  /// Internal state tracking.
  BtConnectionState _currentState = BtConnectionState.disconnected;

  /// Address of the last connected device (for reconnect).
  String? _lastConnectedAddress;

  /// Current reconnect attempt counter.
  int _reconnectAttempts = 0;

  /// Subscription to incoming data (used to detect disconnects).
  StreamSubscription<String>? _incomingSubscription;

  /// Completer for awaiting a response to a sent command.
  Completer<String>? _responseCompleter;

  /// Command lock — ensures only ONE OBD command is in-flight at a time.
  /// The ELM327 is a half-duplex serial device; sending a new command before
  /// the previous response arrives causes the adapter to reply "STOPPED".
  Completer<void>? _commandLock;

  BluetoothRepositoryImpl(this._datasource);

  @override
  Stream<BtConnectionState> get connectionState => _stateController.stream;

  @override
  bool get isConnected => _currentState == BtConnectionState.connected;

  /// Returns the current state synchronously.
  BtConnectionState get currentState => _currentState;

  @override
  Future<Either<Failure, List<({String name, String address})>>>
  discoverDevices() async {
    try {
      _setState(BtConnectionState.scanning);

      final devices = <({String name, String address})>[];

      await for (final device in _datasource.discoverDevices()) {
        devices.add((name: device.name, address: device.address));
      }

      // Return to disconnected after scan completes
      if (_currentState == BtConnectionState.scanning) {
        _setState(BtConnectionState.disconnected);
      }

      return Right(devices);
    } catch (e) {
      _setState(BtConnectionState.disconnected);
      return Left(Failure.bluetooth(message: 'Discovery failed: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> connect(String address) async {
    try {
      _setState(BtConnectionState.connecting);
      _lastConnectedAddress = address;

      // Establish SPP connection
      await _datasource.connect(address);

      // Listen for incoming data and disconnects
      _incomingSubscription?.cancel();
      _incomingSubscription = _datasource.incomingData.listen(
        _onResponse,
        onError: _onConnectionError,
      );

      // Run ELM327 initialization sequence
      _setState(BtConnectionState.initializing);
      final initResult = await _runInitSequence();

      if (initResult.isLeft()) {
        await _datasource.disconnect();
        _setState(BtConnectionState.disconnected);
        return initResult;
      }

      // Successfully connected and initialized
      _reconnectAttempts = 0;
      _setState(BtConnectionState.connected);
      return const Right(null);
    } catch (e) {
      _setState(BtConnectionState.disconnected);
      return Left(Failure.bluetooth(message: 'Connection failed: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> disconnect() async {
    try {
      _incomingSubscription?.cancel();
      _incomingSubscription = null;
      await _datasource.disconnect();
      _lastConnectedAddress = null;
      _reconnectAttempts = 0;
      _setState(BtConnectionState.disconnected);
      return const Right(null);
    } catch (e) {
      _setState(BtConnectionState.disconnected);
      return Left(Failure.bluetooth(message: 'Disconnect failed: $e'));
    }
  }

  @override
  Future<Either<Failure, String>> sendCommand(String command) async {
    if (!_datasource.isConnected) {
      return const Left(Failure.bluetooth(message: 'Not connected to device'));
    }

    // Acquire the command lock — only one command at a time.
    // If another command is in progress, wait for it to finish.
    while (_commandLock != null && !_commandLock!.isCompleted) {
      await _commandLock!.future;
    }
    _commandLock = Completer<void>();

    try {
      // Retry logic: OBD commands can timeout on first attempt while the
      // ELM327 adapter auto-detects the vehicle's communication protocol.
      for (
        int attempt = 1;
        attempt <= AppConfig.obdCommandMaxRetries;
        attempt++
      ) {
        try {
          final response = await _sendAndWaitForResponse(command);
          return Right(response);
        } on TimeoutException {
          if (attempt >= AppConfig.obdCommandMaxRetries) {
            return Left(
              Failure.obd(
                message: 'Command timeout after $attempt attempts: $command',
                rawResponse: null,
              ),
            );
          }
          // Wait before retrying
          await Future<void>.delayed(
            const Duration(milliseconds: AppConfig.obdCommandRetryDelayMs),
          );
        } catch (e) {
          if (attempt >= AppConfig.obdCommandMaxRetries) {
            return Left(Failure.bluetooth(message: 'Send failed: $e'));
          }
          await Future<void>.delayed(
            const Duration(milliseconds: AppConfig.obdCommandRetryDelayMs),
          );
        }
      }

      // Should not reach here, but satisfy the type system
      return Left(
        Failure.obd(message: 'Command failed: $command', rawResponse: null),
      );
    } finally {
      // Release the command lock so the next queued command can proceed.
      _commandLock!.complete();
    }
  }

  // --- Private Methods ---

  /// Runs the ELM327 initialization sequence (ATZ, ATE0, ATL0, ATS0, ATSP0).
  ///
  /// Verifies: FR-102 (ELM327 initialization)
  Future<Either<Failure, void>> _runInitSequence() async {
    for (int i = 0; i < Elm327Commands.initSequence.length; i++) {
      final command = Elm327Commands.initSequence[i];

      try {
        final response = await _sendAndWaitForResponse(command);

        // First command (ATZ) should return version string
        if (command == Elm327Commands.reset) {
          if (!Elm327Parser.isVersionResponse(response)) {
            return Left(
              Failure.obd(
                message:
                    'ELM327 reset failed: expected version string, got "$response"',
                rawResponse: response,
              ),
            );
          }
        } else {
          // All other init commands should return "OK"
          if (!Elm327Parser.isOk(response)) {
            // Check for known error conditions
            if (Elm327Parser.isError(response)) {
              return Left(
                Failure.obd(
                  message: 'ELM327 init command "$command" returned error',
                  rawResponse: response,
                ),
              );
            }
            // Some clones return extra characters; be lenient if response contains OK
            if (!response.toUpperCase().contains('OK')) {
              return Left(
                Failure.obd(
                  message:
                      'ELM327 init command "$command" unexpected response: "$response"',
                  rawResponse: response,
                ),
              );
            }
          }
        }
      } on TimeoutException {
        return Left(
          Failure.obd(
            message: 'ELM327 init timeout on command "$command"',
            rawResponse: null,
          ),
        );
      }
    }

    return const Right(null);
  }

  /// Sends a command and waits for the response with timeout.
  Future<String> _sendAndWaitForResponse(String command) async {
    // Create a completer for the response
    _responseCompleter = Completer<String>();

    // Send the command
    // ignore: avoid_print
    print('[OBD-CMD] >>> SENDING: "$command"');
    await _datasource.send(command);

    // Wait for response with timeout
    final response = await _responseCompleter!.future.timeout(
      const Duration(milliseconds: AppConfig.elmResponseTimeoutMs),
    );

    // ignore: avoid_print
    print('[OBD-CMD] <<< RECEIVED: "$response" (for command "$command")');
    _responseCompleter = null;
    return response;
  }

  /// Handles incoming responses from the datasource.
  void _onResponse(String response) {
    if (_responseCompleter != null && !_responseCompleter!.isCompleted) {
      _responseCompleter!.complete(response);
    }
  }

  /// Handles connection errors (unexpected disconnect).
  ///
  /// Implements auto-reconnect logic (A.6):
  /// - Transitions to reconnecting state
  /// - Retries up to btMaxReconnectAttempts times
  /// - Uses linear backoff (btReconnectDelayMs * attempt)
  void _onConnectionError(Object error) {
    if (_currentState == BtConnectionState.disconnected) {
      return; // Intentional disconnect, don't reconnect
    }

    // Cancel pending response
    if (_responseCompleter != null && !_responseCompleter!.isCompleted) {
      _responseCompleter!.completeError(error);
      _responseCompleter = null;
    }

    // Attempt auto-reconnect
    _attemptReconnect();
  }

  /// Attempts to reconnect to the last known device.
  ///
  /// Verifies: FR-103 (auto-reconnect, 3 retries)
  Future<void> _attemptReconnect() async {
    if (_lastConnectedAddress == null) {
      _setState(BtConnectionState.disconnected);
      return;
    }

    if (_reconnectAttempts >= AppConfig.btMaxReconnectAttempts) {
      _setState(BtConnectionState.disconnected);
      _reconnectAttempts = 0;
      return;
    }

    _setState(BtConnectionState.reconnecting);
    _reconnectAttempts++;

    // Linear backoff: delay * attempt
    final delay = Duration(
      milliseconds: AppConfig.btReconnectDelayMs * _reconnectAttempts,
    );
    await Future<void>.delayed(delay);

    // Try reconnecting
    final result = await connect(_lastConnectedAddress!);

    if (result.isLeft()) {
      // Will recurse via _onConnectionError if it fails again,
      // but guard against infinite loops with attempt counter
      if (_reconnectAttempts >= AppConfig.btMaxReconnectAttempts) {
        _setState(BtConnectionState.disconnected);
        _reconnectAttempts = 0;
      }
    }
  }

  /// Updates the connection state and notifies listeners.
  void _setState(BtConnectionState newState) {
    if (_currentState == newState) return;
    _currentState = newState;
    _stateController.add(newState);
  }

  /// Dispose all resources.
  void dispose() {
    _incomingSubscription?.cancel();
    _stateController.close();
  }
}
