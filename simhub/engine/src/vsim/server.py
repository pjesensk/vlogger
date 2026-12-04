"""TCP server exposing the ELM327 bridge (T-PROD-113).

One :class:`Elm327Session` per client connection, all sharing the same
tester-side CAN client. The server never reads vehicle values itself; it
translates what the ECU put on the virtual bus.
"""

from __future__ import annotations

import logging
import socketserver
import threading
from typing import Optional

from vsim.elm327 import Elm327Session, ObdTransport, split_lines
from vsim.scenario import AdapterIdentity

LOG = logging.getLogger("vsim.server")
MAX_LINE = 256
IDLE_TIMEOUT_S = 600.0


class _Handler(socketserver.BaseRequestHandler):
    server: Elm327Server

    def handle(self) -> None:
        sock = self.request
        sock.settimeout(IDLE_TIMEOUT_S)
        session = Elm327Session(self.server.adapter, self.server.transport)
        buffer = ""
        LOG.info("client connected: %s", self.client_address)
        try:
            sock.sendall(b"\r\n>")  # a real adapter shows a bare prompt when ready
            while True:
                chunk = sock.recv(1024)
                if not chunk:
                    return
                lines, buffer = split_lines(buffer + chunk.decode("ascii", errors="ignore"))
                if len(buffer) > MAX_LINE:
                    buffer = ""
                for line in lines:
                    sock.sendall(session.process(line[:MAX_LINE]).encode("ascii"))
        except (OSError, TimeoutError):
            return
        finally:
            LOG.info("client disconnected: %s", self.client_address)


class Elm327Server(socketserver.ThreadingTCPServer):
    """Threaded TCP server; ``port=0`` picks a free port (used by tests)."""

    allow_reuse_address = True
    daemon_threads = True

    def __init__(
        self, host: str, port: int, adapter: AdapterIdentity, transport: ObdTransport
    ) -> None:
        super().__init__((host, port), _Handler)
        self.adapter = adapter
        self.transport = transport
        self._thread: Optional[threading.Thread] = None

    @property
    def bound_port(self) -> int:
        return int(self.server_address[1])

    def start(self) -> None:
        self._thread = threading.Thread(target=self.serve_forever, name="elm-tcp", daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self.shutdown()
        self.server_close()
        if self._thread is not None:
            self._thread.join(timeout=1.0)
