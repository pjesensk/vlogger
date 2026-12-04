"""Shared fixtures: real frontend profiles are the single source of truth."""

from pathlib import Path

import can
import pytest

from support import CHANNELS, make_profile, make_scenario

REPO_ROOT = Path(__file__).resolve().parents[3]
PROFILE_DIR = REPO_ROOT / "frontend" / "assets" / "vehicle_profiles"
VEHICLES_DIR = REPO_ROOT / "simhub" / "vehicles"


@pytest.fixture(scope="session")
def profile_dir() -> Path:
    return PROFILE_DIR


@pytest.fixture(scope="session")
def vehicles_dir() -> Path:
    return VEHICLES_DIR


@pytest.fixture
def profile():
    return make_profile()


@pytest.fixture
def scenario(profile):
    return make_scenario(profile)


@pytest.fixture
def channel():
    return f"vsim-test-{next(CHANNELS)}"


@pytest.fixture
def bus_factory(channel):
    buses = []

    def create():
        bus = can.Bus(interface="virtual", channel=channel, receive_own_messages=False)
        buses.append(bus)
        return bus

    yield create
    for bus in buses:
        bus.shutdown()
