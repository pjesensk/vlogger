/// Bluetooth data source — abstract interface for BLE communication.
///
/// This is the low-level adapter that talks directly to the BLE hardware.
/// Concrete implementation uses flutter_blue_plus for BLE GATT communication
/// with ELM327-based OBD adapters (e.g., Vgate iCar Pro BLE 4.0).
/// The repository layer (BluetoothRepositoryImpl) orchestrates this with
/// error handling and state management.
///
/// Implemented: BluetoothBleDatasourceImpl (BLE GATT) and TcpElm327DatasourceImpl
/// (ELM327 over TCP for the SimHub simulator or a Wi-Fi adapter).
abstract class BluetoothDatasource {
  /// Start scanning for Bluetooth Classic devices.
  Stream<BluetoothDeviceInfo> discoverDevices();

  /// Connect to device at [address] via SPP.
  Future<void> connect(String address);

  /// Disconnect current connection.
  Future<void> disconnect();

  /// Send [data] string to connected device.
  /// Appends '\r' terminator automatically.
  Future<void> send(String data);

  /// Stream of incoming data from the connected device.
  Stream<String> get incomingData;

  /// Whether currently connected.
  bool get isConnected;

  /// The address/identifier of the currently connected device.
  /// Returns empty string when not connected.
  /// Used for diagnostic traceability and session logging.
  String get connectedAddress;
}

/// Simple device info returned during scan.
class BluetoothDeviceInfo {
  final String name;
  final String address;
  final bool isBonded;

  const BluetoothDeviceInfo({
    required this.name,
    required this.address,
    this.isBonded = false,
  });
}
