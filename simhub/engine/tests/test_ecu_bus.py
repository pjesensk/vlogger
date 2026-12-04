"""Virtual ECU bus behaviour: continuous emission and request/response (T-PROD-112)."""

import time

import can
import pytest

from vsim import isotp
from vsim.ecu import VirtualEcu


def _frame(arbitration_id, payload):
    return can.Message(
        arbitration_id=arbitration_id, data=isotp.encode_single(payload), is_extended_id=False
    )


def test_broadcast_once_sends_one_frame_per_active_pid(profile, scenario, bus_factory):
    listener = bus_factory()
    unit = VirtualEcu(profile, scenario, bus_factory())
    assert unit.broadcast_once() == 4  # 01, 05, 0C, 0D (10 is no_data, 04 absent)
    frames = [listener.recv(timeout=0.5) for _ in range(4)]
    assert all(frame is not None for frame in frames)
    base = scenario.ecu.broadcast_base_id
    assert {f.arbitration_id for f in frames} == {
        base + scenario.pids.index(p) for p in ("01", "05", "0C", "0D")
    }
    for frame in frames:
        assert len(frame.data) == 8
        assert isotp.decode_single(bytes(frame.data))[0] == 0x41


def test_emits_from_start_without_any_client_request(profile, scenario, bus_factory):
    listener = bus_factory()
    unit = VirtualEcu(profile, scenario, bus_factory())
    unit.start()
    try:
        deadline = time.monotonic() + 3
        seen = 0
        while seen < 8 and time.monotonic() < deadline:
            if listener.recv(timeout=0.2):
                seen += 1
        assert seen >= 8
        assert unit.frames_sent >= 8
    finally:
        unit.stop()


def test_request_response_over_bus(profile, scenario, bus_factory):
    tester = bus_factory()
    unit = VirtualEcu(profile, scenario, bus_factory())
    unit.start()
    try:
        tester.send(_frame(0x7DF, b"\x01\x05"))
        deadline = time.monotonic() + 3
        while time.monotonic() < deadline:
            message = tester.recv(timeout=0.2)
            if message and message.arbitration_id == 0x7E8:
                assert isotp.decode_single(bytes(message.data)) == b"\x41\x05\x82"
                return
        pytest.fail("no response from ECU")
    finally:
        unit.stop()


def test_physical_request_id_is_also_answered(profile, scenario, bus_factory):
    tester = bus_factory()
    unit = VirtualEcu(profile, scenario, bus_factory())
    unit.start()
    try:
        tester.send(_frame(0x7E0, b"\x04"))
        deadline = time.monotonic() + 3
        while time.monotonic() < deadline:
            message = tester.recv(timeout=0.2)
            if message and message.arbitration_id == 0x7E8:
                assert isotp.decode_single(bytes(message.data)) == b"\x44"
                return
        pytest.fail("no response from ECU")
    finally:
        unit.stop()


def test_ignores_other_ids_and_non_single_frames(profile, scenario, bus_factory):
    tester = bus_factory()
    unit = VirtualEcu(profile, scenario, bus_factory())
    unit.start()
    try:
        tester.send(_frame(0x123, b"\x03"))
        tester.send(
            can.Message(arbitration_id=0x7DF, data=bytes([0x10, 0x20]), is_extended_id=False)
        )
        deadline = time.monotonic() + 0.5
        while time.monotonic() < deadline:
            message = tester.recv(timeout=0.1)
            assert message is None or message.arbitration_id != 0x7E8
    finally:
        unit.stop()
