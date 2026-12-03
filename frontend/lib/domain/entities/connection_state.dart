/// Represents the Bluetooth connection state machine.
///
/// States follow the diagram in plan.md Section 6:
/// Disconnected → Scanning → Connecting → Initializing → Connected
/// Connected → Reconnecting (on unexpected disconnect)
enum BtConnectionState {
  /// No active connection. Initial state.
  disconnected,

  /// Scanning for ELM327 devices via Bluetooth.
  scanning,

  /// SPP connection attempt in progress.
  connecting,

  /// BT connected, running ELM327 AT init sequence.
  initializing,

  /// Fully connected and ready for OBD commands.
  connected,

  /// Connection lost unexpectedly, attempting auto-reconnect.
  reconnecting,
}
