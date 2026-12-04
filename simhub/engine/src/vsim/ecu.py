"""Virtual ECU: emits scenario signals on a CAN bus and answers OBD-II requests.

Wire mapping (synthetic, documented in ``simhub/engine/README.md``):

* Continuous signal frames: identifier ``ecu.broadcast_base_id + index`` where
  ``index`` is the PID's position in the sorted scenario PID list. Payload is a
  single ISO 15765-2 frame holding the positive OBD response (``41 <pid> <data>``
  or ``62 <pid> <data>``).
* Requests arrive on the functional or physical request identifier and are
  answered on ``ecu.response_id``.

Values depend only on scenario time and seed (noise is keyed by seed, PID and
sample tick), so they do not depend on how often a client polls.
"""

from __future__ import annotations

import random
import threading
import time
from typing import Callable, Iterable, List, Optional, Set

import can

from vsim import dtc, isotp
from vsim.profile import Profile
from vsim.scenario import Scenario, SignalSpec

MODE_01 = 0x01
MODE_03 = 0x03
MODE_04 = 0x04
MODE_07 = 0x07
MODE_22 = 0x22
BITMASK_PIDS = (0x00, 0x20, 0x40, 0x60)


class SignalModel:
    """Computes the value of every scenario PID at a given scenario time."""

    def __init__(self, profile: Profile, scenario: Scenario) -> None:
        self._profile = profile
        self._scenario = scenario
        self._sample_s = scenario.sample_period_ms / 1000.0
        self.pids: List[str] = list(scenario.pids)
        self.standard_supported: Set[int] = {
            int(pid, 16)
            for pid in self.pids
            if not profile.get(pid).extended
            and any(not ph.signals[pid].no_data for ph in scenario.phases if pid in ph.signals)
        }

    def phase_index(self, elapsed: float) -> int:
        return self._scenario.locate(elapsed)[0]

    def is_silent(self, elapsed: float) -> bool:
        return self._scenario.phases[self.phase_index(elapsed)].silent

    def data_bytes(self, pid: str, elapsed: float) -> Optional[bytes]:
        """Raw data bytes (A..D plus suffix) for ``pid``, or None if not answered."""
        index, phase_elapsed = self._scenario.locate(elapsed)
        phase = self._scenario.phases[index]
        signal = phase.signals.get(pid)
        if signal is None or signal.no_data:
            return None
        if signal.raw is not None:
            return signal.raw + signal.suffix
        codec = self._profile.get(pid).codec
        value = self._value(pid, signal, phase.duration_s, phase_elapsed, elapsed)
        return codec.encode(value) + signal.suffix

    def _value(
        self,
        pid: str,
        signal: SignalSpec,
        duration: float,
        phase_elapsed: float,
        elapsed: float,
    ) -> float:
        value = signal.value
        if signal.end is not None:
            fraction = min(max(phase_elapsed / duration, 0.0), 1.0)
            value += (signal.end - signal.value) * fraction
        if signal.noise:
            tick = int(elapsed / self._sample_s)
            rng = random.Random(f"{self._scenario.seed}:{pid}:{tick}")
            value += rng.uniform(-signal.noise, signal.noise)
        return value

    def response_payload(self, pid: str, elapsed: float) -> Optional[bytes]:
        """Positive response (``41``/``62`` + PID + data) for a scenario PID."""
        if pid not in self._profile.pids or pid not in self.pids:
            return None
        spec = self._profile.get(pid)
        data = self.data_bytes(pid, elapsed)
        if data is None:
            return None
        mode = 0x62 if spec.extended else 0x41
        return bytes([mode]) + spec.pid_bytes + data


class VirtualEcu:
    """Single virtual engine ECU attached to a CAN bus."""

    def __init__(
        self,
        profile: Profile,
        scenario: Scenario,
        bus: can.BusABC,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self.profile = profile
        self.scenario = scenario
        self.model = SignalModel(profile, scenario)
        self._bus = bus
        self._clock = clock
        self._start = clock()
        self._cleared = False
        self._stop = threading.Event()
        self._threads: List[threading.Thread] = []
        self.frames_sent = 0

    def elapsed(self) -> float:
        return self._clock() - self._start

    # -- request handling (pure, unit-testable) -----------------------------------

    def handle_request(self, payload: bytes, elapsed: Optional[float] = None) -> Optional[bytes]:
        """Return the response payload for an OBD request, or None for no answer."""
        now = self.elapsed() if elapsed is None else elapsed
        if not payload or self.model.is_silent(now):
            return None
        mode = payload[0]
        if mode == MODE_01 and len(payload) == 2:
            return self._mode01(payload[1], now)
        if mode == MODE_22 and len(payload) == 3:
            return self._mode22(payload[1:3].hex().upper(), now)
        if mode in (MODE_03, MODE_07) and len(payload) == 1:
            return self._dtc_response(mode)
        if mode == MODE_04 and len(payload) == 1:
            self._cleared = True
            return bytes([0x44])
        return None

    def _mode01(self, pid_value: int, now: float) -> Optional[bytes]:
        if pid_value in BITMASK_PIDS:
            return bytes([0x41, pid_value]) + self._support_mask(pid_value)
        return self.model.response_payload(f"{pid_value:02X}", now)

    def _mode22(self, pid: str, now: float) -> Optional[bytes]:
        spec = self.profile.pids.get(pid)
        if spec is None or not spec.extended or pid not in self.model.pids:
            return bytes([0x7F, MODE_22, 0x31])  # requestOutOfRange
        return self.model.response_payload(pid, now)

    def _support_mask(self, base: int) -> bytes:
        """Bitmask of PIDs base+1..base+0x20; the last bit announces the next mask."""
        mask = 0
        for offset in range(1, 33):
            if base + offset in self.model.standard_supported or (
                offset == 32 and any(p > base + 32 for p in self.model.standard_supported)
            ):
                mask |= 1 << (32 - offset)
        return mask.to_bytes(4, "big")

    def _dtc_response(self, mode: int) -> bytes:
        codes: Iterable[str] = ()
        if not self._cleared:
            codes = self.scenario.stored_dtcs if mode == MODE_03 else self.scenario.pending_dtcs
        encoded = dtc.encode_dtcs(codes)
        # ISO 15765-4: service byte, DTC count, then the two-byte codes.
        return bytes([mode + 0x40, len(encoded) // 2]) + bytes(encoded)

    # -- bus I/O -------------------------------------------------------------------

    def _send(self, arbitration_id: int, payload: bytes) -> None:
        message = can.Message(
            arbitration_id=arbitration_id,
            data=isotp.encode_single(payload),
            is_extended_id=False,
        )
        try:
            self._bus.send(message)
            self.frames_sent += 1
        except can.CanError:
            pass  # bus shutting down

    def broadcast_once(self) -> int:
        """Emit one frame per active signal; returns how many frames were sent."""
        now = self.elapsed()
        if self.model.is_silent(now):
            return 0
        sent = 0
        for index, pid in enumerate(self.model.pids):
            payload = self.model.response_payload(pid, now)
            if payload is not None:
                self._send(self.scenario.ecu.broadcast_base_id + index, payload)
                sent += 1
        return sent

    def _broadcast_loop(self) -> None:
        period = self.scenario.ecu.broadcast_period_ms / 1000.0
        while not self._stop.is_set():
            self.broadcast_once()
            self._stop.wait(period)

    def _request_loop(self) -> None:
        ids = {self.scenario.ecu.functional_request_id, self.scenario.ecu.physical_request_id}
        while not self._stop.is_set():
            try:
                message = self._bus.recv(timeout=0.05)
            except can.CanError:
                return
            if message is None or message.arbitration_id not in ids:
                continue
            payload = isotp.decode_single(bytes(message.data))
            response = self.handle_request(payload) if payload else None
            if response:
                self._send(self.scenario.ecu.response_id, response)

    def start(self) -> None:
        """Begin emitting immediately; no client action is required (FR-PROD-008)."""
        self._start = self._clock()
        for target, name in ((self._broadcast_loop, "ecu-tx"), (self._request_loop, "ecu-rx")):
            thread = threading.Thread(target=target, name=name, daemon=True)
            thread.start()
            self._threads.append(thread)

    def stop(self) -> None:
        self._stop.set()
        for thread in self._threads:
            thread.join(timeout=1.0)
        self._threads.clear()
