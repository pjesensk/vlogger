"""Scenario loader and validation tests (T-PROD-111)."""

import copy

import pytest

from vsim.profile import parse_profile
from vsim.scenario import ScenarioError, load_scenario, parse_scenario

PROFILE_DOC = {
    "vehicle": {"name": "Test", "year": 2020},
    "pids": {
        "standard": [
            {"pid": "0C", "formula": "((A*256)+B)/4", "min": 0, "max": 8000, "unit": "rpm"},
            {"pid": "05", "formula": "A-40", "min": -40, "max": 215, "unit": "C"},
            {"pid": "01", "formula": "A%128", "min": 0, "max": 127},
        ],
        "extended": [{"pid": "2C01", "formula": "A-40", "min": -40, "max": 215}],
    },
}

BASE = {
    "schema": 1,
    "synthetic": True,
    "seed": 7,
    "defaults": {"05": 90},
    "stored_dtcs": ["p0300"],
    "phases": [
        {"name": "idle", "duration_s": 10, "signals": {"0C": {"value": 800, "noise": 20}}},
        {"name": "run", "duration_s": 20, "signals": {"0C": 3000, "2C01": 70}},
    ],
}


@pytest.fixture
def profile():
    return parse_profile(PROFILE_DOC, "test")


def doc(**changes):
    document = copy.deepcopy(BASE)
    document.update(changes)
    return document


def test_valid_scenario(profile):
    scenario = parse_scenario(doc(), profile)
    assert scenario.stored_dtcs == ("P0300",)
    assert scenario.pids == ("05", "0C", "2C01")
    assert scenario.total_duration_s == 30
    assert scenario.phases[0].signals["05"].value == 90  # default inherited
    assert scenario.ecu.response_id == 0x7E8
    assert scenario.adapter.identity == "ELM327 v1.5"


def test_phase_selection_by_time(profile):
    scenario = parse_scenario(doc(), profile)
    assert scenario.phase_at(0).name == "idle"
    assert scenario.phase_at(9.99).name == "idle"
    assert scenario.phase_at(10).name == "run"
    assert scenario.phase_at(30).name == "idle"  # loops
    assert scenario.phase_at(-5).name == "idle"


def test_no_loop_holds_last_phase(profile):
    scenario = parse_scenario(doc(loop=False), profile)
    assert scenario.phase_at(1000).name == "run"


def test_ecu_and_adapter_overrides(profile):
    scenario = parse_scenario(
        doc(
            ecu={"response_id": "0x7E9", "broadcast_period_ms": 50},
            adapter={"identity": "OBDII to RS232 v2.1", "battery_voltage": 13.8},
        ),
        profile,
    )
    assert scenario.ecu.response_id == 0x7E9
    assert scenario.ecu.broadcast_period_ms == 50
    assert scenario.adapter.identity == "OBDII to RS232 v2.1"
    assert scenario.adapter.battery_voltage == 13.8


def test_raw_override_for_non_invertible(profile):
    phases = [{"duration_s": 5, "signals": {"01": {"raw": "85", "suffix": ""}}}]
    scenario = parse_scenario(doc(phases=phases), profile)
    assert scenario.phases[0].signals["01"].raw == b"\x85"


def test_no_data_signal_is_allowed(profile):
    phases = [{"duration_s": 5, "signals": {"2C01": {"no_data": True}}}]
    assert parse_scenario(doc(phases=phases), profile).phases[0].signals["2C01"].no_data


def test_silent_phase(profile):
    phases = [{"duration_s": 5, "silent": True}]
    assert parse_scenario(doc(phases=phases), profile).phases[0].silent


@pytest.mark.parametrize(
    ("changes", "message"),
    [
        ({"schema": 2}, "schema"),
        ({"synthetic": False}, "synthetic"),
        ({"profile": "other"}, "targets profile"),
        ({"sample_period_ms": 1}, "sample_period_ms"),
        ({"phases": []}, "phases"),
        ({"phases": [5]}, "mapping"),
        ({"phases": [{"signals": {}}]}, "duration_s"),
        ({"phases": [{"duration_s": 0}]}, "duration_s must be"),
        ({"phases": [{"duration_s": 1, "signals": []}]}, "mapping of PID"),
        ({"phases": [{"duration_s": 1, "signals": {"FF": 1}}]}, "not defined in profile"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": 99999}}]}, "outside profile range"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": {"value": 7990, "noise": 50}}}]}, "range"),
        ({"phases": [{"duration_s": 1, "signals": {"01": 5}}]}, "not invertible"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": {"raw": "01"}}}]}, "formula needs 2"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": {"raw": "zz"}}}]}, "invalid hex"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": {"noise": -1}}}]}, "noise"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": {"bogus": 1}}}]}, "unknown signal"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": True}}]}, "number or mapping"),
        ({"phases": [{"duration_s": 1, "signals": {"0C": "x"}}]}, "number or mapping"),
        (
            {"phases": [{"duration_s": 1, "signals": {"0C": {"raw": "0102", "suffix": "030405"}}}]},
            "data bytes",
        ),
        ({"stored_dtcs": ["X1234"]}, "invalid DTC"),
        ({"pending_dtcs": ["P03"]}, "invalid DTC"),
        ({"ecu": {"response_id": "0x800"}}, "11-bit"),
        ({"ecu": {"broadcast_period_ms": 1}}, "broadcast_period_ms"),
        ({"ecu": {"response_id": "zz"}}, "integer"),
        ({"ecu": []}, "'ecu'"),
        ({"adapter": []}, "'adapter'"),
    ],
)
def test_invalid_scenarios(profile, changes, message):
    with pytest.raises(ScenarioError, match=message):
        parse_scenario(doc(**changes), profile)


def test_document_must_be_mapping(profile):
    with pytest.raises(ScenarioError, match="mapping"):
        parse_scenario([], profile)


def test_load_from_file(profile, tmp_path):
    import yaml

    path = tmp_path / "scenario.yaml"
    path.write_text(yaml.safe_dump(doc()), encoding="utf-8")
    assert load_scenario(path, profile).seed == 7


def test_load_missing_and_invalid_file(profile, tmp_path):
    with pytest.raises(ScenarioError, match="cannot read"):
        load_scenario(tmp_path / "none.yaml", profile)
    bad = tmp_path / "bad.yaml"
    bad.write_text("a: [", encoding="utf-8")
    with pytest.raises(ScenarioError, match="invalid YAML"):
        load_scenario(bad, profile)
