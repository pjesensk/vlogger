"""Tester-side CAN client tests (T-PROD-113)."""

import can
import pytest

from vsim import isotp
from vsim.can_client import CanClient
from vsim.ecu import VirtualEcu


@pytest.fixture
def tester_and_ecu(profile, scenario, bus_factory):
    client = CanClient(bus_factory())
    ecu = VirtualEcu(profile, scenario, bus_factory())
    client.start()
    ecu.start()
    yield client, ecu
    ecu.stop()
    client.stop()


def test_request_returns_ecu_response(tester_and_ecu):
    client, _ = tester_and_ecu
    responses = client.request(b"\x01\x05", 0x7DF, 2.0)
    assert [(r.arbitration_id, r.payload) for r in responses] == [(0x7E8, b"\x41\x05\x82")]


def test_physical_request_id_is_answered(tester_and_ecu):
    client, _ = tester_and_ecu
    responses = client.request(b"\x01\x05", 0x7E0, 2.0)
    assert responses and responses[0].payload == b"\x41\x05\x82"


def test_unsupported_pid_returns_nothing_within_timeout(tester_and_ecu):
    client, _ = tester_and_ecu
    assert client.request(b"\x01\x04", 0x7DF, 0.2) == []


def test_broadcasts_are_not_mistaken_for_responses(tester_and_ecu):
    client, _ = tester_and_ecu
    client.request(b"\x01\x05", 0x7DF, 2.0)  # let broadcasts flow meanwhile
    assert client.request(b"\x01\x04", 0x7DF, 0.3) == []


def test_seconds_since_frame_tracks_bus_activity(bus_factory):
    clock = iter([103.5]).__next__
    client = CanClient(bus_factory(), clock=clock)
    assert client.seconds_since_frame() is None
    client._last_frame = 100.0
    assert client.seconds_since_frame() == pytest.approx(3.5)


def test_reader_records_last_frame(bus_factory):
    sender = bus_factory()
    client = CanClient(bus_factory())
    client.start()
    try:
        sender.send(can.Message(arbitration_id=0x600, data=bytes(8), is_extended_id=False))
        for _ in range(50):
            if client.seconds_since_frame() is not None:
                break
            client._stop.wait(0.05)
        assert client.seconds_since_frame() is not None
    finally:
        client.stop()


def test_send_failure_yields_no_response(bus_factory):
    class BrokenBus(can.BusABC):
        def __init__(self):
            super().__init__(channel="broken")

        def send(self, msg, timeout=None):
            raise can.CanError("bus off")

        def _recv_internal(self, timeout):
            return None, False

        def shutdown(self):
            pass

    client = CanClient(BrokenBus())
    assert client.request(b"\x01\x05", 0x7DF, 0.1) == []


def test_ignores_malformed_response_frames(bus_factory):
    sender = bus_factory()
    client = CanClient(bus_factory())
    client.start()
    try:
        sender.send(can.Message(arbitration_id=0x7E8, data=bytes(8), is_extended_id=False))
        assert isotp.decode_single(bytes(8)) is None
        assert client.request(b"\x01\x05", 0x7DF, 0.2) == []
    finally:
        client.stop()
