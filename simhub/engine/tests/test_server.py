"""End-to-end: TCP ELM327 client -> bridge -> virtual CAN -> ECU (T-PROD-113)."""

import socket

import pytest

from vsim.can_client import CanClient
from vsim.ecu import VirtualEcu
from vsim.server import Elm327Server


class Terminal:
    """Minimal adapter client: send a command, read until the '>' prompt."""

    def __init__(self, port):
        self.sock = socket.create_connection(("127.0.0.1", port), timeout=5)
        self.read_prompt()  # initial prompt

    def read_prompt(self):
        data = b""
        while not data.endswith(b">"):
            chunk = self.sock.recv(1024)
            if not chunk:
                break
            data += chunk
        return data.decode("ascii")

    def send(self, command):
        self.sock.sendall(command.encode("ascii") + b"\r")
        return self.read_prompt()

    def close(self):
        self.sock.close()


@pytest.fixture
def stack(profile, scenario, bus_factory):
    ecu = VirtualEcu(profile, scenario, bus_factory())
    client = CanClient(bus_factory())
    server = Elm327Server("127.0.0.1", 0, scenario.adapter, client)
    ecu.start()
    client.start()
    server.start()
    terminals = []

    def connect():
        terminal = Terminal(server.bound_port)
        terminals.append(terminal)
        return terminal

    yield connect
    for terminal in terminals:
        terminal.close()
    server.stop()
    client.stop()
    ecu.stop()


def init(terminal):
    for command in ("ATZ", "ATE0", "ATL0", "ATS0", "ATSP0"):
        terminal.send(command)


def test_initial_prompt_and_identity(stack):
    terminal = stack()
    assert terminal.send("ATZ").endswith("ELM327 v1.5\r\n\r\n>")


def test_pid_query_round_trip(stack):
    terminal = stack()
    init(terminal)
    first = terminal.send("0105")
    assert first == "SEARCHING...\r410582\r\r>"
    assert terminal.send("0105") == "410582\r\r>"


def test_unsupported_pid_is_no_data(stack):
    terminal = stack()
    init(terminal)
    terminal.send("0105")
    assert terminal.send("0104") == "NO DATA\r\r>"


def test_mode_03_returns_count_and_pairs(stack):
    terminal = stack()
    init(terminal)
    terminal.send("0105")
    terminal.send("ATS1")
    assert terminal.send("03") == "43 02 03 00 01 71\r\r>"
    assert terminal.send("07") == "47 01 04 20\r\r>"


def test_unknown_command_is_question_mark(stack):
    terminal = stack()
    assert terminal.send("BOGUS") == "BOGUS\r?\r\n\r\n>"


def test_two_clients_are_independent(stack):
    first, second = stack(), stack()
    first.send("ATE0")
    assert second.send("ATI").startswith("ATI\r")  # echo still on for the second client
    assert first.send("ATI") == "ELM327 v1.5\r\n\r\n>"


def test_split_command_across_packets(stack):
    terminal = stack()
    terminal.send("ATE0")
    terminal.sock.sendall(b"AT")
    terminal.sock.sendall(b"I\r")
    assert terminal.read_prompt() == "ELM327 v1.5\r\n\r\n>"


def test_oversized_garbage_does_not_kill_the_server(stack):
    terminal = stack()
    terminal.sock.sendall(b"Z" * 1000 + b"\r")
    assert terminal.read_prompt().endswith(">")
    assert terminal.send("ATI").endswith(">")


def test_server_survives_client_disconnect(stack):
    stack().close()
    assert stack().send("ATI").endswith(">")
