"""Golden frames and scenario-story behaviour of the shipped scenarios (T-PROD-114)."""

import statistics

import pytest

from test_vehicles import load, series
from vsim.ecu import VirtualEcu


@pytest.fixture
def ecu_for(profile_dir, vehicles_dir, bus_factory):
    def build(name):
        profile, scenario, _ = load(name, profile_dir, vehicles_dir)
        return VirtualEcu(profile, scenario, bus_factory())

    return build


@pytest.mark.parametrize(
    ("name", "stored", "pending"),
    [
        ("bmw_m140i", "430203000171", "47010420"),
        ("lada_niva", "430202170562", "47010118"),
        ("chevrolet_lacetti", "430205050171", "47010107"),
    ],
)
def test_golden_dtc_frames(name, stored, pending, ecu_for):
    ecu = ecu_for(name)
    assert ecu.handle_request(b"\x03", elapsed=0).hex().upper() == stored
    assert ecu.handle_request(b"\x07", elapsed=0).hex().upper() == pending


GOLDEN = [
    # (vehicle, request, elapsed s, response) - only noise-free signals
    ("bmw_m140i", "010D", 5.0, "410D00"),  # parked
    ("bmw_m140i", "222C02", 65.0, "622C022328"),  # 900 mbar -> raw 9000
    ("bmw_m140i", "222C02", 95.0, "622C024268"),  # 1700 mbar -> raw 17000
    ("lada_niva", "0101", 0.0, "410182"),  # raw override: MIL on + 2 DTCs
    ("lada_niva", "010D", 5.0, "410D00"),
    ("lada_niva", "011F", 15.0, "411F000F"),  # run time ramps 1 s per second
    ("lada_niva", "011F", 105.0, "411F0069"),
    ("chevrolet_lacetti", "0103", 5.0, "410301"),  # open loop while cold
    ("chevrolet_lacetti", "0103", 35.0, "410302"),  # closed loop afterwards
    ("chevrolet_lacetti", "010D", 70.0, "410D00"),  # always stationary
    ("chevrolet_lacetti", "011C", 0.0, "411C06"),
    ("chevrolet_lacetti", "0121", 0.0, "4121007B"),
]


@pytest.mark.parametrize(("name", "request_hex", "elapsed", "expected"), GOLDEN)
def test_golden_mode_frames(name, request_hex, elapsed, expected, ecu_for):
    ecu = ecu_for(name)
    response = ecu.handle_request(bytes.fromhex(request_hex), elapsed=elapsed)
    assert response is not None
    assert response.hex().upper() == expected


def test_lada_overheats_only_on_the_hill_climb(profile_dir, vehicles_dir):
    profile, _, model = load("lada_niva", profile_dir, vehicles_dir)
    peaks = [max(series(profile, model, "05", phase)) for phase in range(5)]
    assert peaks[3] >= 97  # OVERHEAT
    assert max(peaks[:3] + peaks[4:]) < 95
    loads = [statistics.mean(series(profile, model, "04", p)) for p in range(5)]
    assert loads.index(max(loads)) == 3


def test_bmw_voltage_drops_in_the_final_phase(profile_dir, vehicles_dir):
    profile, _, model = load("bmw_m140i", profile_dir, vehicles_dir)
    healthy = [min(series(profile, model, "42", phase)) for phase in range(4)]
    anomaly = series(profile, model, "42", 4)
    assert min(healthy) > 13.8
    assert max(anomaly) < 11.6
    assert statistics.mean(anomaly) == pytest.approx(11.2, abs=0.15)


def test_bmw_reaches_boost_on_the_highway(profile_dir, vehicles_dir):
    profile, _, model = load("bmw_m140i", profile_dir, vehicles_dir)
    manifold = [statistics.mean(series(profile, model, "0B", p)) for p in range(5)]
    assert manifold.index(max(manifold)) == 3
    assert manifold[3] > 150


def test_lacetti_idle_hunts_then_nearly_stalls_then_recovers(profile_dir, vehicles_dir):
    profile, _, model = load("chevrolet_lacetti", profile_dir, vehicles_dir)
    rpm = [series(profile, model, "0C", phase) for phase in range(5)]
    spread = [max(r) - min(r) for r in rpm]
    assert spread[2] > 3 * spread[1]  # hunting is far more erratic than a steady idle
    assert statistics.mean(rpm[3]) < 600  # stall risk
    assert statistics.mean(rpm[4]) > 780  # recovered
    ltft = [statistics.mean(series(profile, model, "07", p)) for p in range(5)]
    assert min(ltft) >= 11 and ltft[3] == max(ltft)  # chronic lean, worst at stall risk
    o2 = [statistics.mean(series(profile, model, "14", p)) for p in range(5)]
    assert o2[3] < 0.25 < o2[1]  # O2 sensor stuck low during the lean event
