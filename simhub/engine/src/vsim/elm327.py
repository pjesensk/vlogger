"""ELM327 text-protocol session (T-PROD-113).

A pure state machine: feed it one command line, get back the exact bytes a
physical ELM327 would write to the wire (echo, response lines, ``>`` prompt). It
produces no vehicle data; OBD requests are forwarded to an :class:`ObdTransport`
(the CAN client) and the answers are only formatted as text (FR-PROD-009).

Behaviours reproduced from real adapters: echo/linefeed/space/header toggles
and their power-on defaults, ``ATZ`` resetting them, ``SEARCHING...`` on the
first OBD request while the protocol is on auto, ``UNABLE TO CONNECT`` when the
search fails, ``NO DATA`` once connected, ``?`` for unknown or malformed input,
and the ``\\r\\r>`` response framing.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import List, Optional, Protocol, Tuple

from vsim.scenario import AdapterIdentity

PROMPT = ">"
DEFAULT_REQUEST_ID = 0x7DF
DEFAULT_TIMEOUT_S = 0.2  # ATST default 0x32 * 4 ms
_HEX_REQUEST = re.compile(r"^(?:[0-9A-F]{2}){1,7}$")
_HEX_HEADER = re.compile(r"^[0-9A-F]{3}$")

# AT commands that are accepted and answered OK without changing visible behaviour.
_ACCEPTED = frozenset({"CAF0", "CAF1", "M0", "M1", "AL", "NL", "BI", "R0", "R1", "V0", "V1"})
_ACCEPTED_PREFIXES = ("CRA", "CF", "CM", "FC", "TA", "SR", "RA", "AR", "AT", "CFC")


@dataclass(frozen=True)
class CanResponse:
    """One response frame payload as seen by the adapter."""

    arbitration_id: int
    payload: bytes


class ObdTransport(Protocol):
    """Sends an OBD request on the bus and returns the answers (possibly none)."""

    def request(self, payload: bytes, request_id: int, timeout_s: float) -> List[CanResponse]:
        """Return all responses received within ``timeout_s``."""
        ...


class Elm327Session:
    """State for one client connection to the adapter."""

    def __init__(
        self,
        adapter: AdapterIdentity,
        transport: ObdTransport,
        response_timeout_s: float = DEFAULT_TIMEOUT_S,
    ) -> None:
        self._adapter = adapter
        self._transport = transport
        self._default_timeout = response_timeout_s
        self._last_command = ""
        self._reset_state()

    def _reset_state(self) -> None:
        self.echo = True
        self.linefeeds = True
        self.spaces = True
        self.headers = False
        self.auto_protocol = True
        self.protocol_digit = "0"
        self.connected = False
        self.request_id = DEFAULT_REQUEST_ID
        self.timeout_s = self._default_timeout

    # -- public API ----------------------------------------------------------------

    def process(self, line: str) -> str:
        """Handle one received command line (without its terminating CR)."""
        text = line if line.strip() else self._last_command  # bare CR repeats last command
        if line.strip():
            self._last_command = line
        command = text.replace(" ", "").upper()
        echo = line if self.echo else None  # echo state before the command takes effect
        if not command:  # nothing to repeat: echo the CR and show a fresh prompt
            return (f"{echo}\r" if echo is not None else "") + PROMPT
        return self._frame(echo, self._dispatch(command))

    # -- framing ---------------------------------------------------------------------

    def _eol(self) -> str:
        return "\r\n" if self.linefeeds else "\r"

    def _frame(self, echo: Optional[str], lines: List[str]) -> str:
        eol = self._eol()
        out = f"{echo}\r" if echo is not None else ""
        out += "".join(item + eol for item in lines)
        return out + eol + PROMPT

    # -- dispatch ----------------------------------------------------------------------

    def _dispatch(self, command: str) -> List[str]:
        if command.startswith("AT"):
            return self._at(command[2:])
        if not _HEX_REQUEST.match(command):
            return ["?"]
        return self._obd(bytes.fromhex(command))

    def _at(self, cmd: str) -> List[str]:
        for handler in (self._at_info, self._at_toggle):
            result = handler(cmd)
            if result is not None:
                return result
        if cmd.startswith(("SP", "TP")):
            return self._at_protocol(cmd)
        if cmd.startswith("ST"):
            return self._at_timeout(cmd[2:])
        if cmd.startswith("SH"):
            return self._at_header(cmd[2:])
        if cmd in _ACCEPTED or cmd.startswith(_ACCEPTED_PREFIXES):
            return ["OK"]
        return ["?"]

    def _at_info(self, cmd: str) -> Optional[List[str]]:
        if cmd in ("Z", "WS"):
            if cmd == "Z":
                self._reset_state()
            else:
                self.connected = False
            return ["", self._adapter.identity]
        if cmd == "D":
            self._reset_state()
            return ["OK"]
        info = {
            "I": self._adapter.identity,
            "@1": self._adapter.device_description,
            "RV": f"{self._adapter.battery_voltage:.1f}V",
        }
        if cmd in info:
            return [info[cmd]]
        if cmd == "DP":
            return [self._protocol_name()]
        if cmd == "DPN":
            return [self._protocol_number()]
        return None

    def _at_toggle(self, cmd: str) -> Optional[List[str]]:
        attributes = {"E": "echo", "L": "linefeeds", "S": "spaces", "H": "headers"}
        if len(cmd) == 2 and cmd[0] in attributes and cmd[1] in "01":
            setattr(self, attributes[cmd[0]], cmd[1] == "1")
            return ["OK"]
        return None

    def _at_protocol(self, cmd: str) -> List[str]:
        value = cmd[2:]
        if not re.fullmatch(r"A?[0-9A-C]", value):
            return ["?"]
        digit = value[-1]
        self.auto_protocol = value.startswith("A") or digit == "0"
        self.protocol_digit = digit
        self.connected = False
        return ["OK"]

    def _at_timeout(self, hex_value: str) -> List[str]:
        if not re.fullmatch(r"[0-9A-F]{1,2}", hex_value):
            return ["?"]
        value = int(hex_value, 16)
        self.timeout_s = self._default_timeout if value == 0 else value * 0.004
        return ["OK"]

    def _at_header(self, hex_value: str) -> List[str]:
        if not _HEX_HEADER.match(hex_value) or int(hex_value, 16) > 0x7FF:
            return ["?"]
        self.request_id = int(hex_value, 16)
        return ["OK"]

    def _protocol_name(self) -> str:
        if self.auto_protocol:
            return self._adapter.protocol
        return self._adapter.protocol.removeprefix("AUTO, ")

    def _protocol_number(self) -> str:
        if self.auto_protocol:
            return self._adapter.protocol_number
        return self._adapter.protocol_number.lstrip("A")

    # -- OBD ------------------------------------------------------------------------------

    def _obd(self, payload: bytes) -> List[str]:
        searching = self.auto_protocol and not self.connected
        lines = ["SEARCHING..."] if searching else []
        responses = self._transport.request(payload, self.request_id, self.timeout_s)
        if not responses:
            lines.append("UNABLE TO CONNECT" if searching else "NO DATA")
            return lines
        self.connected = True
        lines.extend(self._format(response) for response in responses)
        return lines

    def _format(self, response: CanResponse) -> str:
        tokens = [f"{b:02X}" for b in response.payload]
        if self.headers:
            # ISO 15765-4 with headers on: identifier, PCI length byte, then data.
            tokens = [f"{response.arbitration_id:03X}", f"{len(response.payload):02X}", *tokens]
        return (" " if self.spaces else "").join(tokens)


def split_lines(buffer: str) -> Tuple[List[str], str]:
    """Split received text on CR (LF is ignored). Returns (complete lines, remainder)."""
    cleaned = buffer.replace("\n", "")
    if "\r" not in cleaned:
        return [], cleaned
    *complete, rest = cleaned.split("\r")
    return complete, rest
