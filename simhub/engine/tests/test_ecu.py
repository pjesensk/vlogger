"""Virtual ECU request handling and signal model tests (T-PROD-112)."""

import pytest

from support import make_scenario
from vsim import dtc, isotp
from vsim.ecu import SignalModel, VirtualEcu


class FakeClock:
    def __init__(self):
        self.now = 1000.0

    def __call__(self):
        return self.now


@pytest.fixture
def ecu(profile, scenario, bus_factory):
    clock = FakeClock()
    unit = VirtualEcu(profile, scenario, bus_factory(), clock=clock)
    unit.clock = clock
    yield unit
    unit.stop()


def test_dtc_roundtrip_and_known_encodings():
    assert dtc.encode_dtc("P0300") == b"\x03\x00"
    assert dtc.encode_dtc("p0171") == b"\x01\x71"
    assert dtc.encode_dtc("C0035") == b"\x00\x35".replace(b"\x00", b"\x40")
    assert dtc.encode_dtc("B0100") == b"\x81\x00"
    assert dtc.encode_dtc("U0100") == b"\xc1\x00"
    for code in ("P0300", "P2A3F", "C1234", "B3FFF", "U0001"):
        assert dtc.decode_dtc(tuple(dtc.encode_dtc(code))) == code
    assert dtc.encode_dtcs(["P0300", "P0171"]) == [3, 0, 1, 0x71]
    with pytest.raises(ValueError, match="invalid DTC"):
        dtc.encode_dtc("X0000")


def test_isotp_single_frame():
    frame = isotp.encode_single(b"\x01\x0c")
    assert frame == bytes([2, 1, 0x0C, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA])
    assert isotp.decode_single(frame) == b"\x01\x0c"
    assert isotp.decode_single(b"") is None
    assert isotp.decode_single(bytes([0x10, 0x20])) is None  # first frame of multi-frame
    assert isotp.decode_single(bytes([0x00, 1])) is None
    assert isotp.decode_single(bytes([0x05, 1])) is None  # truncated
    with pytest.raises(ValueError, match="single frame payload"):
        isotp.encode_single(b"")
    with pytest.raises(ValueError, match="single frame payload"):
        isotp.encode_single(bytes(8))


def test_mode01_values_decode_through_profile(ecu, profile):
    response = ecu.handle_request(b"\x01\x05", elapsed=0)
    assert response == b"\x41\x05" + profile.get("05").codec.encode(90)
    assert response[2] - 40 == 90
    rpm = ecu.handle_request(b"\x01\x0c", elapsed=12)  # 2 s into a 1000..3000 rpm ramp
    assert profile.get("0C").codec.decode(list(rpm[2:])) == pytest.approx(1400, abs=1)


def test_phase_is_driven_by_time_not_queries(ecu):
    idle = {ecu.handle_request(b"\x01\x0c", elapsed=1) for _ in range(500)}
    assert len(idle) == 1  # polling rate does not advance phases
    assert ecu.handle_request(b"\x01\x0c", elapsed=1) != ecu.handle_request(b"\x01\x0c", elapsed=15)


def test_noise_is_deterministic_per_seed(profile):
    def sample(seed):
        model = SignalModel(profile, make_scenario(profile, seed=seed))
        return [model.data_bytes("0C", t / 10) for t in range(50)]

    assert sample(1) == sample(1)
    assert sample(1) != sample(2)


def test_noise_stays_within_band(ecu, profile):
    codec = profile.get("0C").codec
    for tick in range(100):
        data = ecu.model.data_bytes("0C", tick * 0.1 % 10)
        assert 774 <= codec.decode(list(data)) <= 826


def test_unsupported_and_no_data_pids(ecu):
    assert ecu.handle_request(b"\x01\x10", elapsed=0) is None  # scenario marks no_data
    assert ecu.handle_request(b"\x01\x7f", elapsed=0) is None  # not in profile
    assert ecu.handle_request(b"\x01\x04", elapsed=0) is None  # in profile, not in scenario


def test_raw_override_for_nonlinear_pid(ecu):
    assert ecu.handle_request(b"\x01\x01", elapsed=0) == b"\x41\x01\x85"


def test_mode22_extended_pid(ecu, profile):
    scenario = make_scenario(profile, defaults={"05": 90, "2C01": 70})
    unit = VirtualEcu(profile, scenario, ecu._bus)
    assert unit.handle_request(bytes([0x22, 0x2C, 0x01]), elapsed=0) == b"\x62\x2c\x01\x6e"
    assert unit.handle_request(bytes([0x22, 0x2C, 0x02]), elapsed=0) == b"\x7f\x22\x31"
    assert unit.handle_request(bytes([0x22, 0x00, 0x05]), elapsed=0) == b"\x7f\x22\x31"


def test_supported_pid_bitmask(ecu):
    mask = ecu.handle_request(b"\x01\x00", elapsed=0)
    assert mask[:2] == b"\x41\x00"
    bits = int.from_bytes(mask[2:], "big")
    for pid in (0x01, 0x05, 0x0C, 0x0D):
        assert bits & (1 << (32 - pid)), hex(pid)
    assert not bits & (1 << (32 - 0x10))  # no_data PID is not advertised
    assert not bits & 1  # nothing beyond 0x20, so no continuation
    assert ecu.handle_request(b"\x01\x20", elapsed=0) == b"\x41\x20\x00\x00\x00\x00"


def test_dtc_modes_and_clear(ecu):
    # ISO 15765-4: service byte, DTC count, then two-byte codes.
    assert ecu.handle_request(b"\x03", elapsed=0) == bytes([0x43, 2, 3, 0, 1, 0x71])
    assert ecu.handle_request(b"\x07", elapsed=0) == bytes([0x47, 1, 4, 0x20])
    assert ecu.handle_request(b"\x04", elapsed=0) == b"\x44"
    assert ecu.handle_request(b"\x03", elapsed=0) == bytes([0x43, 0])
    assert ecu.handle_request(b"\x07", elapsed=0) == bytes([0x47, 0])


@pytest.mark.parametrize(
    "payload", [b"", b"\x01", b"\x01\x0c\x00", b"\x09\x02", b"\x03\x00", b"\x22"]
)
def test_malformed_or_unsupported_requests_get_no_answer(ecu, payload):
    assert ecu.handle_request(payload, elapsed=0) is None


def test_silent_phase_stops_everything(ecu):
    assert ecu.handle_request(b"\x01\x05", elapsed=21) is None
    assert ecu.handle_request(b"\x03", elapsed=21) is None
    ecu.clock.now += 21
    assert ecu.broadcast_once() == 0
