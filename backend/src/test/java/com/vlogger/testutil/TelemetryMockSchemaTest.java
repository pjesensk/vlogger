package com.vlogger.testutil;

import com.influxdb.query.FluxRecord;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

/** R2-S05-AC2: synthetic in-code telemetry uses the frontend uploader's stored schema. */
class TelemetryMockSchemaTest {

    @Test
    void twoVehicleMocksMatchStoredTelemetrySchema() {
        Instant captured = Instant.parse("2026-12-07T10:00:00.123456789Z");
        for (String vehicle : new String[]{"bmw_m140i", "lada_niva"}) {
            FluxRecord record = InfluxTestHelper.createObdRecord(
                    "prometheus", "0C", "Engine RPM", "rpm", 850.0, captured, vehicle);

            assertThat(record.getValues()).containsExactlyInAnyOrderEntriesOf(Map.of(
                    "_measurement", "prometheus",
                    "_field", "gauge",
                    "_value", 850.0,
                    "_time", captured,
                    "vehicle_id", vehicle,
                    "pid", "0C",
                    "metric_name", "Engine RPM",
                    "unit", "rpm"));
            assertThat(record.getMeasurement()).isEqualTo("prometheus");
            assertThat(record.getField()).isEqualTo("gauge");
            assertThat(record.getValue()).isEqualTo(850.0);
            assertThat(record.getTime()).isEqualTo(captured);
            assertThat(record.getValueByKey("pid")).isEqualTo("0C");
            assertThat(record.getValueByKey("vehicle_id")).isEqualTo(vehicle);
        }
    }
}
