"""Tester-side CAN client used by the ELM327 bridge (T-PROD-113).

A background reader drains the bus continuously (so periodic ECU broadcasts never
pile up), records when the last frame was seen, and routes ISO 15765-4 response
frames (0x7E8..0x7EF) to the request path. The client never creates values.
"""

from __future__ import annotations

import queue
import threading
import time
from typing import Callable, List, Optional

import can

from vsim import isotp
from vsim.elm327 import CanResponse

RESPONSE_ID_RANGE = range(0x7E8, 0x7F0)
_GRACE_S = 0.005  # wait briefly for additional ECUs after the first answer


class CanClient:
    """Sends OBD requests as single frames and collects the replies."""

    def __init__(self, bus: can.BusABC, clock: Callable[[], float] = time.monotonic) -> None:
        self._bus = bus
        self._clock = clock
        self._responses: queue.Queue[CanResponse] = queue.Queue()
        self._lock = threading.Lock()
        self._stop = threading.Event()
        self._thread: Optional[threading.Thread] = None
        self._last_frame: Optional[float] = None

    def start(self) -> None:
        self._thread = threading.Thread(target=self._reader, name="can-rx", daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._stop.set()
        if self._thread is not None:
            self._thread.join(timeout=1.0)

    def seconds_since_frame(self) -> Optional[float]:
        """Seconds since any frame was seen; None if the bus has been silent so far."""
        return None if self._last_frame is None else self._clock() - self._last_frame

    def _reader(self) -> None:
        while not self._stop.is_set():
            try:
                message = self._bus.recv(timeout=0.1)
            except can.CanError:
                return
            if message is None:
                continue
            self._last_frame = self._clock()
            if message.arbitration_id in RESPONSE_ID_RANGE:
                payload = isotp.decode_single(bytes(message.data))
                if payload:
                    self._responses.put(CanResponse(message.arbitration_id, payload))

    def _drain(self) -> None:
        while True:
            try:
                self._responses.get_nowait()
            except queue.Empty:
                return

    def request(self, payload: bytes, request_id: int, timeout_s: float) -> List[CanResponse]:
        """Send ``payload`` and return every response seen within the timeout."""
        with self._lock:
            self._drain()
            frame = can.Message(
                arbitration_id=request_id, data=isotp.encode_single(payload), is_extended_id=False
            )
            try:
                self._bus.send(frame)
            except can.CanError:
                return []
            try:
                first = self._responses.get(timeout=timeout_s)
            except queue.Empty:
                return []
            results = [first]
            deadline = self._clock() + _GRACE_S
            while (remaining := deadline - self._clock()) > 0:
                try:
                    results.append(self._responses.get(timeout=remaining))
                except queue.Empty:
                    break
            return results
