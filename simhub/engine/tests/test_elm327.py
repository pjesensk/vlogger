"""ELM327 session behaviour tests (T-PROD-113, FR-PROD-009)."""

from typing import List

import pytest

from vsim.elm327 import CanResponse, Elm327Session
from vsim.scenario import AdapterIdentity


class FakeTransport:
    def __init__(self, responses=None):
        self.responses: List[CanResponse] = responses if responses is not None else []
        self.requests = []

    def request(self, payload, request_id, timeout_s):
        self.requests.append((payload, request_id, timeout_s))
        return list(self.responses)


def ecu_reply(payload: bytes, arbitration_id=0x7E8):
    return [CanResponse(arbitration_id, payload)]


@pytest.fixture
def transport():
    return FakeTransport(ecu_reply(b"\x41\x0c\x1a\xf8"))


@pytest.fixture
def session(transport):
    return Elm327Session(AdapterIdentity(), transport)


def configured(session):
    """Session after the frontend init sequence: ATZ ATE0 ATL0 ATS0 ATSP0."""
    for command in ("ATZ", "ATE0", "ATL0", "ATS0", "ATSP0"):
        session.process(command)
    return session


def test_power_on_defaults_echo_and_framing(session):
    assert session.process("ATI") == "ATI\rELM327 v1.5\r\n\r\n>"


def test_atz_returns_blank_line_then_identity(session):
    assert session.process("ATZ") == "ATZ\r\r\nELM327 v1.5\r\n\r\n>"


def test_frontend_init_sequence(session):
    assert session.process("ATZ").endswith("ELM327 v1.5\r\n\r\n>")
    assert session.process("ATE0") == "ATE0\rOK\r\n\r\n>"  # last echo: the command disabling it
    assert session.process("ATL0") == "OK\r\r>"
    assert session.process("ATS0") == "OK\r\r>"
    assert session.process("ATSP0") == "OK\r\r>"
    assert session.process("ATH0") == "OK\r\r>"
    assert session.process("ATAT1") == "OK\r\r>"
    assert session.process("ATST32") == "OK\r\r>"


def test_first_obd_request_searches_then_answers(session):
    configured(session)
    assert session.process("010C") == "SEARCHING...\r410C1AF8\r\r>"


def test_spaces_toggle(session):
    configured(session)
    session.process("010C")  # connects
    assert session.process("010C") == "410C1AF8\r\r>"
    session.process("ATS1")
    assert session.process("010C") == "41 0C 1A F8\r\r>"


def test_headers_on_formats_identifier_and_length(session):
    configured(session)
    session.process("010C")
    session.process("ATH1")
    assert session.process("010C") == "7E804410C1AF8\r\r>"
    session.process("ATS1")
    assert session.process("010C") == "7E8 04 41 0C 1A F8\r\r>"


def test_no_data_after_connected(session, transport):
    configured(session)
    session.process("010C")
    transport.responses = []
    assert session.process("0110") == "NO DATA\r\r>"


def test_unable_to_connect_when_search_fails(session, transport):
    transport.responses = []
    configured(session)
    assert session.process("010C") == "SEARCHING...\rUNABLE TO CONNECT\r\r>"
    assert session.process("010C") == "SEARCHING...\rUNABLE TO CONNECT\r\r>"


def test_recovers_when_source_returns(session, transport):
    transport.responses = []
    configured(session)
    session.process("010C")
    transport.responses = ecu_reply(b"\x41\x05\x82")
    assert session.process("0105") == "SEARCHING...\r410582\r\r>"
    assert session.process("0105") == "410582\r\r>"


def test_fixed_protocol_does_not_search(session):
    configured(session)
    assert session.process("ATSP6") == "OK\r\r>"
    assert session.process("010C") == "410C1AF8\r\r>"
    assert session.process("ATDPN") == "6\r\r>"
    assert session.process("ATDP") == "ISO 15765-4 (CAN 11/500)\r\r>"


@pytest.mark.parametrize(
    "command", ["HELLO", "ATXYZ", "010", "0G0C", "ATSPZ", "ATSTZZZ", "ATSHFFFF"]
)
def test_unknown_or_malformed_commands_return_question_mark(session, command):
    configured(session)
    assert session.process(command) == "?\r\r>"


def test_info_commands(session):
    configured(session)
    assert session.process("ATRV") == "12.6V\r\r>"
    assert session.process("ATDP") == "AUTO, ISO 15765-4 (CAN 11/500)\r\r>"
    assert session.process("ATDPN") == "A6\r\r>"
    assert session.process("AT@1") == "VLogger SimHub (synthetic)\r\r>"


def test_adapter_identity_is_configurable(transport):
    adapter = AdapterIdentity(identity="ELM327 v2.1", battery_voltage=13.84)
    session = Elm327Session(adapter, transport)
    assert "ELM327 v2.1" in session.process("ATZ")
    assert "13.8V" in session.process("ATRV")
