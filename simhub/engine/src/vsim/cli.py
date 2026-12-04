"""Command line entry point: ``vsim --profile P.yaml --scenario S.yaml --port 35000``."""

from __future__ import annotations

import argparse
import logging
import signal
import sys
import threading
from pathlib import Path
from typing import List, Optional

import can

from vsim import SYNTHETIC_NOTICE, __version__
from vsim.can_client import CanClient
from vsim.ecu import VirtualEcu
from vsim.profile import ProfileError, load_profile
from vsim.scenario import ScenarioError, load_scenario
from vsim.server import Elm327Server

LOG = logging.getLogger("vsim")
DEFAULT_PORT = 35000


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="vsim", description=SYNTHETIC_NOTICE)
    parser.add_argument("--profile", required=True, type=Path, help="vehicle profile YAML")
    parser.add_argument("--scenario", required=True, type=Path, help="scenario YAML")
    parser.add_argument("--host", default="127.0.0.1", help="bind address (default: localhost)")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="ELM327 TCP port")
    parser.add_argument(
        "--can-channel", default=None, help="virtual bus channel (default: per-process)"
    )
    parser.add_argument("--validate-only", action="store_true", help="validate files and exit")
    parser.add_argument("--version", action="version", version=f"vsim {__version__}")
    return parser


def run(args: argparse.Namespace, stop: Optional[threading.Event] = None) -> int:
    """Run until ``stop`` is set (or a signal arrives); returns the exit status."""
    try:
        profile = load_profile(args.profile)
        scenario = load_scenario(args.scenario, profile)
    except (ProfileError, ScenarioError) as exc:
        LOG.error("invalid configuration: %s", exc)
        return 2
    if args.validate_only:
        LOG.info("OK: %s / %s (%d PIDs)", profile.vehicle_id, args.scenario, len(scenario.pids))
        return 0

    channel = args.can_channel or f"vsim-{profile.vehicle_id}-{id(scenario):x}"
    ecu_bus = can.Bus(interface="virtual", channel=channel, receive_own_messages=False)
    tester_bus = can.Bus(interface="virtual", channel=channel, receive_own_messages=False)
    ecu = VirtualEcu(profile, scenario, ecu_bus)
    client = CanClient(tester_bus)
    server = Elm327Server(args.host, args.port, scenario.adapter, client)
    event = stop or threading.Event()
    try:
        ecu.start()  # signals flow before any TCP client connects (FR-PROD-008)
        client.start()
        server.start()
        LOG.info("%s", SYNTHETIC_NOTICE)
        LOG.info(
            "%s (%s) listening on %s:%d, bus %s",
            profile.name,
            profile.vehicle_id,
            args.host,
            server.bound_port,
            channel,
        )
        for sig in (signal.SIGINT, signal.SIGTERM):
            if threading.current_thread() is threading.main_thread():
                signal.signal(sig, lambda *_: event.set())
        event.wait()
    finally:
        server.stop()
        client.stop()
        ecu.stop()
        ecu_bus.shutdown()
        tester_bus.shutdown()
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    return run(build_parser().parse_args(argv))


if __name__ == "__main__":
    sys.exit(main())
