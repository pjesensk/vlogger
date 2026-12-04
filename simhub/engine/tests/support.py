"""Shared test helpers: a small synthetic profile/scenario on a virtual CAN bus."""

import itertools

from vsim.profile import parse_profile
from vsim.scenario import parse_scenario

PROFILE_DOC = {
    "vehicle": {"name": "Test Car", "year": 2020, "protocol": "can"},
    "pids": {
        "standard": [
            {"pid": "04", "formula": "(A*100)/255", "min": 0, "max": 100, "unit": "%"},
            {"pid": "05", "formula": "A-40", "min": -40, "max": 215, "unit": "C"},
            {"pid": "0C", "formula": "((A*256)+B)/4", "min": 0, "max": 8000, "unit": "rpm"},
            {"pid": "0D", "formula": "A", "min": 0, "max": 255, "unit": "km/h"},
            {"pid": "10", "formula": "((A*256)+B)/100", "min": 0, "max": 600, "unit": "g/s"},
            {"pid": "01", "formula": "A%128", "min": 0, "max": 127},
        ],
        "extended": [{"pid": "2C01", "formula": "A-40", "min": -40, "max": 215, "unit": "C"}],
    },
}

SCENARIO_DOC = {
    "schema": 1,
    "synthetic": True,
    "seed": 42,
    "sample_period_ms": 100,
    "ecu": {"broadcast_period_ms": 20},
    "stored_dtcs": ["P0300", "P0171"],
    "pending_dtcs": ["P0420"],
    "defaults": {"05": 90, "0D": 0, "10": {"no_data": True}, "01": {"raw": "85"}},
    "phases": [
        {"name": "idle", "duration_s": 10, "signals": {"0C": {"value": 800, "noise": 25}}},
        {
            "name": "ramp",
            "duration_s": 10,
            "signals": {"0C": {"value": 1000, "end": 3000}, "0D": {"value": 0, "end": 100}},
        },
        {"name": "blackout", "duration_s": 5, "silent": True},
    ],
}

CHANNELS = itertools.count()


def make_profile():
    return parse_profile(PROFILE_DOC, "test")


def make_scenario(profile=None, **overrides):
    document = dict(SCENARIO_DOC)
    document.update(overrides)
    return parse_scenario(document, profile or make_profile())
