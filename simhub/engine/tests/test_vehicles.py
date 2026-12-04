"""Shipped vehicle scenarios against the real frontend profiles (T-PROD-114).

The frontend profile YAML is the single source of truth for PIDs and formulas
(FR-PROD-011); these tests prove the scenarios stay consistent with it.
"""

import pytest

from vsim.ecu import SignalModel, VirtualEcu
from vsim.profile import load_profile
from vsim.scenario import load_scenario

VEHICLES = ("bmw_m140i", "lada_niva", "chevrolet_lacetti")
PHASE_S = 30.0


def load(name, profile_dir, vehicles_dir):
    profile = load_profile(profile_dir / f"{name}.yaml")
    scenario = load_scenario(vehicles_dir / name / "scenario.yaml", profile)
    return profile, scenario, SignalModel(profile, scenario)


def decoded(profile, model, pid, elapsed):
    data = model.data_bytes(pid, elapsed)
    spec = profile.get(pid)
    return spec.codec.decode(list(data[: spec.codec.byte_length]))


def series(profile, model, pid, phase, samples=60):
    start = phase * PHASE_S
    return [decoded(profile, model, pid, start + i * PHASE_S / samples) for i in range(samples)]


@pytest.fixture(params=VEHICLES)
def vehicle(request, profile_dir, vehicles_dir):
    return load(request.param, profile_dir, vehicles_dir)


def test_every_profile_pid_has_a_signal_in_every_phase(vehicle):
    profile, scenario, _ = vehicle
    assert set(scenario.pids) == set(profile.pids)
    for phase in scenario.phases:
        assert set(phase.signals) == set(profile.pids), phase.name


def test_scenarios_are_deterministic_looping_five_phase_trips(vehicle):
    _, scenario, _ = vehicle
    assert scenario.seed == 42
    assert scenario.loop is True
    assert len(scenario.phases) == 5
    assert all(p.duration_s == PHASE_S for p in scenario.phases)


def test_values_stay_inside_profile_ranges_for_the_whole_trip(vehicle):
    profile, scenario, model = vehicle
    for pid, spec in profile.pids.items():
        for step in range(int(scenario.total_duration_s * 10)):
            value = decoded(profile, model, pid, step / 10)
            assert spec.minimum - 1e-6 <= value <= spec.maximum + 1e-6, (pid, step / 10, value)


def test_same_seed_gives_identical_bytes(vehicle):
    profile, scenario, first = vehicle
    second = SignalModel(profile, scenario)
    for pid in scenario.pids:
        for elapsed in (0.0, 17.3, 45.0, 101.9, 149.9):
            assert first.data_bytes(pid, elapsed) == second.data_bytes(pid, elapsed)


def test_support_bitmap_matches_the_scenario_pids(vehicle, bus_factory):
    profile, scenario, _ = vehicle
    response = VirtualEcu(profile, scenario, bus_factory()).handle_request(b"\x01\x00", elapsed=0)
    assert response[:2] == b"\x41\x00"
    mask = int.from_bytes(response[2:6], "big")
    expected = 0
    for pid in scenario.pids:
        if len(pid) == 2 and 1 <= int(pid, 16) <= 0x1F:
            expected |= 1 << (32 - int(pid, 16))
    assert mask & 0xFFFFFFE0 == expected & 0xFFFFFFE0
