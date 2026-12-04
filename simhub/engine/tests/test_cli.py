"""Command line entry point tests (T-PROD-113)."""

import socket
import threading

import pytest
import yaml

from support import PROFILE_DOC, SCENARIO_DOC
from vsim.cli import build_parser, main, run


@pytest.fixture
def files(tmp_path):
    profile = tmp_path / "test.yaml"
    profile.write_text(yaml.safe_dump(PROFILE_DOC), encoding="utf-8")
    scenario = tmp_path / "scenario.yaml"
    scenario.write_text(yaml.safe_dump(SCENARIO_DOC), encoding="utf-8")
    return profile, scenario


def args_for(profile, scenario, *extra):
    return build_parser().parse_args(
        ["--profile", str(profile), "--scenario", str(scenario), *extra]
    )


def test_validate_only_succeeds(files):
    assert run(args_for(*files, "--validate-only")) == 0


def test_validate_only_through_main(files):
    assert main(["--profile", str(files[0]), "--scenario", str(files[1]), "--validate-only"]) == 0


def test_missing_profile_returns_2(files, tmp_path):
    assert run(args_for(tmp_path / "nope.yaml", files[1])) == 2


def test_bad_scenario_returns_2(files, tmp_path):
    bad = tmp_path / "bad.yaml"
    bad.write_text("schema: 1\nsynthetic: false\n", encoding="utf-8")
    assert run(args_for(files[0], bad)) == 2


def test_scenario_referencing_unknown_pid_returns_2(files, tmp_path):
    document = dict(SCENARIO_DOC)
    document["defaults"] = {"FF": 1}
    bad = tmp_path / "unknown-pid.yaml"
    bad.write_text(yaml.safe_dump(document), encoding="utf-8")
    assert run(args_for(files[0], bad)) == 2


def test_defaults():
    namespace = args_for("p.yaml", "s.yaml")
    assert (namespace.host, namespace.port) == ("127.0.0.1", 35000)


def test_serves_until_stopped(files):
    stop = threading.Event()
    probe = socket.socket()
    probe.bind(("127.0.0.1", 0))
    port = probe.getsockname()[1]
    probe.close()
    result = []
    thread = threading.Thread(
        target=lambda: result.append(run(args_for(*files, "--port", str(port)), stop))
    )
    thread.start()
    try:
        client = None
        for _ in range(100):
            try:
                client = socket.create_connection(("127.0.0.1", port), timeout=2)
                break
            except OSError:
                stop.wait(0.05)
        assert client is not None
        client.sendall(b"ATI\r")
        data = b""
        while not data.endswith(b">") or b"ELM327" not in data:
            data += client.recv(1024)
        client.close()
    finally:
        stop.set()
        thread.join(timeout=5)
    assert result == [0]
