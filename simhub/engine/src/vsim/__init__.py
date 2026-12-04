"""vsim — vehicle-agnostic synthetic OBD-II simulator.

A vehicle profile (PIDs and decode formulas, shared with the frontend) plus a
scenario (phases, values, DTCs, adapter identity) spawn a virtual-CAN ECU and an
ELM327-compatible TCP bridge. All output is synthetic; no OEM frame mapping is
claimed (NFR-PROD-006).
"""

__version__ = "0.1.0"

SYNTHETIC_NOTICE = (
    "SYNTHETIC simulator output: values and CAN layout are generated from a scenario; "
    "no OEM frame mapping or safety rating is claimed."
)
