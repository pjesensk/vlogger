import 'dart:io';

import '../../core/config/app_config.dart';
import '../../domain/entities/telemetry_reading.dart';

/// Uploads telemetry data to backend InfluxDB using HTTP line protocol.
///
/// This is the single telemetry record schema of the system (FR-PROD-014). A
/// physical ELM327 adapter and a SimHub simulator produce the same records:
/// ```
/// prometheus,vehicle_id=bmw_m140i,pid=0C,metric_name=Engine\ RPM,unit=rpm gauge=2450.0 1719000000000000000
/// ```
/// `pid` is the hex Mode 01 PID, `metric_name` and `unit` are the vehicle
/// profile's PID `name` and `unit` verbatim. Backend analytics must key on
/// `pid`. Pinned by `influxdb_uploader_test.dart`.
///
/// Implements: FR-501 (data upload to backend)
/// Verifies: G.2f (End-to-end mobile → backend data flow)
class InfluxDbUploader {
  final String _baseUrl;
  final String _org;
  final String _bucket;
  final String _token;
  final HttpClient _client = HttpClient();

  InfluxDbUploader({
    String? baseUrl,
    String? org,
    String? bucket,
    String? token,
  }) : _baseUrl = baseUrl ?? AppConfig.influxDbUrl,
       _org = org ?? AppConfig.influxDbOrg,
       _bucket = bucket ?? AppConfig.influxDbBucket,
       _token = token ?? AppConfig.influxDbToken;

  /// Upload a batch of telemetry readings for a given vehicle.
  ///
  /// Returns true if upload succeeded, false otherwise.
  /// Failures are logged but do not throw — upload is best-effort.
  Future<bool> uploadReadings({
    required String vehicleId,
    required List<TelemetryReading> readings,
  }) async {
    if (readings.isEmpty) return true;

    final lineProtocol = _toLineProtocol(vehicleId, readings);

    try {
      final uri = Uri.parse(
        '$_baseUrl/api/v2/write?org=$_org&bucket=$_bucket&precision=ns',
      );

      final request = await _client.postUrl(uri);
      request.headers.set('Content-Type', 'text/plain; charset=utf-8');
      request.headers.set('Authorization', 'Token $_token');
      request.write(lineProtocol);

      final response = await request.close();
      final statusCode = response.statusCode;

      // Drain the response body
      await response.drain<void>();

      if (statusCode >= 200 && statusCode < 300) {
        return true;
      } else {
        // Log but don't throw — upload is best-effort
        print('[InfluxDB] Upload failed: HTTP $statusCode');
        return false;
      }
    } on SocketException catch (e) {
      print('[InfluxDB] Connection failed: $e');
      return false;
    } on HttpException catch (e) {
      print('[InfluxDB] HTTP error: $e');
      return false;
    } catch (e) {
      print('[InfluxDB] Unexpected error: $e');
      return false;
    }
  }

  /// Convert readings to InfluxDB line protocol format.
  ///
  /// Format: `prometheus,vehicle_id=X,pid=Y,metric_name=Z,unit=W gauge=V T`
  String _toLineProtocol(String vehicleId, List<TelemetryReading> readings) {
    final buffer = StringBuffer();

    for (final reading in readings) {
      // Escape special characters in tag values
      final vId = _escapeTagValue(vehicleId);
      final pid = _escapeTagValue(reading.pidCode);
      final name = _escapeTagValue(reading.pidName);
      final unit = _escapeTagValue(reading.unit);
      final value = reading.value;
      final timestampNs = reading.timestamp.microsecondsSinceEpoch * 1000;

      buffer.writeln(
        'prometheus,vehicle_id=$vId,pid=$pid,metric_name=$name,unit=$unit gauge=$value $timestampNs',
      );
    }

    return buffer.toString();
  }

  /// Escape InfluxDB line protocol special characters in tag values.
  String _escapeTagValue(String value) {
    return value
        .replaceAll(',', r'\,')
        .replaceAll('=', r'\=')
        .replaceAll(' ', r'\ ');
  }

  /// Dispose HTTP client resources.
  void dispose() {
    _client.close();
  }
}
