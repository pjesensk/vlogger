"""Vehicle profile loader.

Reads the same YAML the frontend decodes with
(``frontend/assets/vehicle_profiles/<id>.yaml``). The simulator treats it as a
read-only single source of truth (FR-PROD-011) and never writes to it.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Union

import yaml

from vsim.formula import Codec, FormulaError, compile_formula


class ProfileError(ValueError):
    """The profile file is missing required content."""


@dataclass(frozen=True)
class PidSpec:
    """One PID as declared by the profile."""

    pid: str
    name: str
    unit: str
    formula: str
    minimum: float
    maximum: float
    extended: bool
    codec: Codec

    @property
    def mode(self) -> int:
        """OBD service: 0x22 for extended PIDs, 0x01 otherwise."""
        return 0x22 if self.extended else 0x01

    @property
    def pid_bytes(self) -> bytes:
        return bytes.fromhex(self.pid)


@dataclass(frozen=True)
class Profile:
    """Parsed vehicle profile."""

    vehicle_id: str
    name: str
    year: int
    protocol: str
    pids: Dict[str, PidSpec]

    def get(self, pid: str) -> PidSpec:
        try:
            return self.pids[pid.upper()]
        except KeyError as exc:
            raise ProfileError(f"PID {pid} is not defined in profile {self.vehicle_id}") from exc

    def standard(self) -> List[PidSpec]:
        return [p for p in self.pids.values() if not p.extended]

    def extended(self) -> List[PidSpec]:
        return [p for p in self.pids.values() if p.extended]


def _parse_pid(entry: object, extended: bool, vehicle_id: str) -> PidSpec:
    if not isinstance(entry, dict):
        raise ProfileError(f"{vehicle_id}: PID entry must be a mapping, got {entry!r}")
    try:
        pid = str(entry["pid"]).upper()
        formula = str(entry["formula"])
        bytes.fromhex(pid)
        codec = compile_formula(formula)
    except KeyError as exc:
        raise ProfileError(f"{vehicle_id}: PID entry missing key {exc}") from exc
    except (ValueError, FormulaError) as exc:
        raise ProfileError(f"{vehicle_id}: invalid PID {entry.get('pid')!r}: {exc}") from exc
    expected_length = 2 if extended else 1
    if len(pid) != expected_length * 2:
        raise ProfileError(
            f"{vehicle_id}: PID {pid} must be {expected_length} byte(s) "
            f"({'extended' if extended else 'standard'})"
        )
    return PidSpec(
        pid=pid,
        name=str(entry.get("name", pid)),
        unit=str(entry.get("unit", "")),
        formula=formula,
        minimum=float(entry.get("min", 0)),
        maximum=float(entry.get("max", 255)),
        extended=extended,
        codec=codec,
    )


def parse_profile(document: object, vehicle_id: str) -> Profile:
    """Build a :class:`Profile` from an already-loaded YAML document."""
    if not isinstance(document, dict) or "vehicle" not in document or "pids" not in document:
        raise ProfileError(f"{vehicle_id}: profile needs 'vehicle' and 'pids' sections")
    vehicle = document["vehicle"] or {}
    pid_section = document["pids"] or {}
    pids: Dict[str, PidSpec] = {}
    for key, extended in (("standard", False), ("extended", True)):
        for entry in pid_section.get(key) or []:
            spec = _parse_pid(entry, extended, vehicle_id)
            if spec.pid in pids:
                raise ProfileError(f"{vehicle_id}: duplicate PID {spec.pid}")
            pids[spec.pid] = spec
    return Profile(
        vehicle_id=vehicle_id,
        name=str(vehicle.get("name", vehicle_id)),
        year=int(vehicle.get("year", 0) or 0),
        protocol=str(vehicle.get("protocol", "auto")),
        pids=pids,
    )


def load_profile(path: Union[str, Path]) -> Profile:
    """Load a profile YAML file; the vehicle id is the file stem."""
    file = Path(path)
    try:
        with file.open("r", encoding="utf-8") as handle:
            document = yaml.safe_load(handle)
    except OSError as exc:
        raise ProfileError(f"cannot read profile {file}: {exc}") from exc
    except yaml.YAMLError as exc:
        raise ProfileError(f"invalid YAML in profile {file}: {exc}") from exc
    return parse_profile(document, file.stem)
