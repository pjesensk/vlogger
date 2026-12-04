"""ELM327 session state, settings and multi-line behaviour (T-PROD-113)."""

import pytest

from test_elm327 import FakeTransport, configured, ecu_reply
from vsim.elm327 import CanResponse, Elm327Session, split_lines
from vsim.scenario import AdapterIdentity


@pytest.fixture
def transport():
    return FakeTransport(ecu_reply(b"\x41\x0c\x1a\xf8"))


@pytest.fixture
def session(transport):
    return Elm327Session(AdapterIdentity(), transport)


def test_header_and_timeout_settings_reach_transport(session, transport):
    configured(session)
    assert session.process("ATSH7E0") == "OK\r\r>"
    assert session.process("ATST19") == "OK\r\r>"
    session.process("0105")
    payload, request_id, timeout = transport.requests[-1]
    assert (payload, request_id) == (b"\x01\x05", 0x7E0)
    assert timeout == pytest.approx(0.1)
    session.process("ATST00")
    session.process("0105")
    assert transport.requests[-1][2] == pytest.approx(0.2)


def test_accepted_noop_commands(session):
    configured(session)
    for command in ("ATCAF0", "ATAL", "ATCRA7E8", "ATFCSH7E0", "ATM0"):
        assert session.process(command) == "OK\r\r>"


def test_atd_resets_defaults(session):
    session.process("ATE0")
    assert session.process("ATD") == "OK\r\n\r\n>"
    assert session.process("ATI").startswith("ATI\r")  # echo is back on


def test_atws_disconnects(session):
    configured(session)
    session.process("010C")
    assert session.process("ATWS").startswith("\rELM327")
    assert session.process("010C").startswith("SEARCHING...")


def test_multiple_ecus_answer_on_separate_lines(session, transport):
    configured(session)
    transport.responses = [
        CanResponse(0x7E8, b"\x41\x0c\x1a\xf8"),
        CanResponse(0x7E9, b"\x41\x0c\x1a\xf9"),
    ]
    assert session.process("010C") == "SEARCHING...\r410C1AF8\r410C1AF9\r\r>"


def test_dtc_response_is_forwarded_verbatim(session, transport):
    configured(session)
    session.process("ATS1")
    transport.responses = ecu_reply(bytes([0x43, 2, 3, 0, 1, 0x71]))
    session.process("03")
    assert session.process("03") == "43 02 03 00 01 71\r\r>"


def test_bare_carriage_return_repeats_last_command(session, transport):
    configured(session)
    session.process("010C")
    assert session.process("") == "410C1AF8\r\r>"
    assert transport.requests[-1][0] == b"\x01\x0c"


def test_empty_input_with_no_history_returns_prompt(session):
    assert session.process("") == "\r>"


def test_lowercase_and_spaced_commands(session):
    configured(session)
    assert session.process("at rv") == "12.6V\r\r>"
    assert session.process("01 0c").endswith("410C1AF8\r\r>")


def test_split_lines_handles_cr_lf_and_partials():
    assert split_lines("ATZ\r") == (["ATZ"], "")
    assert split_lines("AT") == ([], "AT")
    assert split_lines("ATE0\r\n010C\rAT") == (["ATE0", "010C"], "AT")
    assert split_lines("\r") == ([""], "")
