"""Scenario schema, loader and profile validation (T-PROD-111).

A scenario is the only per-vehicle input owned by SimHub. It describes adapter
identity, ECU CAN identifiers, DTCs, and time-based phases of synthetic signal
values. PIDs, formulas and ranges come from the shared vehicle profile, never
from the scenario (FR-PROD-011). Every scenario must declare ``synthetic: true``
(NFR-PROD-006).
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Tuple, Union

import yaml

from vsim.profile import Profile

SCHEMA_VERSION = 1
_DTC_PATTERN = re.compile(r"^[PCBU][0-3][0-9A-F]{3}$")
_MAX_DATA_BYTES = 4  # variables A..D
_MAX_DTCS = 2  # service byte + count + 2 x 2 bytes fit one 7-byte ISO-TP single frame


class ScenarioError(ValueError):
    """The scenario is malformed or inconsistent with its profile."""


@dataclass(frozen=True)
class SignalSpec:
    """How one PID behaves: base value plus uniform noise, or explicit raw bytes."""

    value: float = 0.0
    end: Optional[float] = None  # linear ramp from value to end across the phase
    noise: float = 0.0
    raw: Optional[bytes] = None
    suffix: bytes = b""
    no_data: bool = False


@dataclass(frozen=True)
class Phase:
    name: str
    duration_s: float
    signals: Dict[str, SignalSpec]
    silent: bool = False


@dataclass(frozen=True)
class AdapterIdentity:
    identity: str = "ELM327 v1.5"
    device_description: str = "VLogger SimHub (synthetic)"
    protocol: str = "AUTO, ISO 15765-4 (CAN 11/500)"
    protocol_number: str = "A6"
    battery_voltage: float = 12.6


@dataclass(frozen=True)
class EcuIds:
    functional_request_id: int = 0x7DF
    physical_request_id: int = 0x7E0
    response_id: int = 0x7E8
    broadcast_base_id: int = 0x600
    broadcast_period_ms: int = 100


@dataclass(frozen=True)
class Scenario:
    profile_id: str
    description: str
    seed: int
    sample_period_ms: int
    loop: bool
    adapter: AdapterIdentity
    ecu: EcuIds
    stored_dtcs: Tuple[str, ...]
    pending_dtcs: Tuple[str, ...]
    phases: Tuple[Phase, ...]
    pids: Tuple[str, ...] = field(default=())

    @property
    def total_duration_s(self) -> float:
        return sum(p.duration_s for p in self.phases)

    def locate(self, elapsed_s: float) -> Tuple[int, float]:
        """Return (phase index, seconds into that phase); time, not query count, drives it."""
        elapsed = max(elapsed_s, 0.0)
        if self.loop:
            elapsed %= self.total_duration_s
        for index, phase in enumerate(self.phases):
            if elapsed < phase.duration_s:
                return index, elapsed
            elapsed -= phase.duration_s
        last = self.phases[-1]
        return len(self.phases) - 1, last.duration_s

    def phase_index_at(self, elapsed_s: float) -> int:
        return self.locate(elapsed_s)[0]

    def phase_at(self, elapsed_s: float) -> Phase:
        return self.phases[self.phase_index_at(elapsed_s)]


def _hex_bytes(text: object, where: str) -> bytes:
    try:
        return bytes.fromhex(str(text))
    except ValueError as exc:
        raise ScenarioError(f"{where}: invalid hex bytes {text!r}") from exc


def _parse_signal(raw_spec: object, where: str) -> SignalSpec:
    if isinstance(raw_spec, bool):
        raise ScenarioError(f"{where}: signal must be a number or mapping")
    if isinstance(raw_spec, (int, float)):
        return SignalSpec(value=float(raw_spec))
    if not isinstance(raw_spec, dict):
        raise ScenarioError(f"{where}: signal must be a number or mapping")
    unknown = set(raw_spec) - {"value", "end", "noise", "raw", "suffix", "no_data"}
    if unknown:
        raise ScenarioError(f"{where}: unknown signal keys {sorted(unknown)}")
    noise = float(raw_spec.get("noise", 0.0))
    if noise < 0:
        raise ScenarioError(f"{where}: noise must be >= 0")
    return SignalSpec(
        value=float(raw_spec.get("value", 0.0)),
        end=float(raw_spec["end"]) if "end" in raw_spec else None,
        noise=noise,
        raw=_hex_bytes(raw_spec["raw"], where) if "raw" in raw_spec else None,
        suffix=_hex_bytes(raw_spec.get("suffix", ""), where),
        no_data=bool(raw_spec.get("no_data", False)),
    )


def _parse_signals(section: object, where: str) -> Dict[str, SignalSpec]:
    if section is None:
        return {}
    if not isinstance(section, dict):
        raise ScenarioError(f"{where}: 'signals' must be a mapping of PID to signal")
    return {
        str(pid).upper(): _parse_signal(spec, f"{where} PID {pid}") for pid, spec in section.items()
    }


def _parse_phases(
    section: object, defaults: Dict[str, SignalSpec], where: str
) -> Tuple[Phase, ...]:
    if not isinstance(section, list) or not section:
        raise ScenarioError(f"{where}: 'phases' must be a non-empty list")
    phases: List[Phase] = []
    for index, entry in enumerate(section):
        label = f"{where} phase[{index}]"
        if not isinstance(entry, dict):
            raise ScenarioError(f"{label}: must be a mapping")
        try:
            duration = float(entry["duration_s"])
        except (KeyError, TypeError, ValueError) as exc:
            raise ScenarioError(f"{label}: 'duration_s' is required and numeric") from exc
        if duration <= 0:
            raise ScenarioError(f"{label}: duration_s must be > 0")
        signals = dict(defaults)
        signals.update(_parse_signals(entry.get("signals"), label))
        phases.append(
            Phase(
                name=str(entry.get("name", f"phase-{index}")),
                duration_s=duration,
                signals=signals,
                silent=bool(entry.get("silent", False)),
            )
        )
    return tuple(phases)


def _parse_dtcs(section: object, where: str) -> Tuple[str, ...]:
    codes = tuple(str(c).upper() for c in (section or []))
    if len(codes) > _MAX_DTCS:
        raise ScenarioError(f"{where}: at most {_MAX_DTCS} DTCs fit one CAN response frame")
    for code in codes:
        if not _DTC_PATTERN.match(code):
            raise ScenarioError(f"{where}: invalid DTC {code!r} (expected e.g. P0300)")
    return codes


def _int(value: object, where: str) -> int:
    try:
        return int(str(value), 0)
    except ValueError as exc:
        raise ScenarioError(f"{where}: expected an integer, got {value!r}") from exc


def _parse_ecu(section: object) -> EcuIds:
    section = {} if section is None else section
    if not isinstance(section, dict):
        raise ScenarioError("'ecu' must be a mapping")
    base = EcuIds()
    ecu = EcuIds(
        functional_request_id=_int(
            section.get("functional_request_id", base.functional_request_id), "ecu"
        ),
        physical_request_id=_int(
            section.get("physical_request_id", base.physical_request_id), "ecu"
        ),
        response_id=_int(section.get("response_id", base.response_id), "ecu"),
        broadcast_base_id=_int(section.get("broadcast_base_id", base.broadcast_base_id), "ecu"),
        broadcast_period_ms=_int(
            section.get("broadcast_period_ms", base.broadcast_period_ms), "ecu"
        ),
    )
    if ecu.broadcast_period_ms < 10:
        raise ScenarioError("ecu.broadcast_period_ms must be >= 10")
    for name in ("functional_request_id", "physical_request_id", "response_id"):
        if not 0 < getattr(ecu, name) <= 0x7FF:
            raise ScenarioError(f"ecu.{name} must be an 11-bit identifier")
    return ecu


def _parse_adapter(section: object) -> AdapterIdentity:
    section = {} if section is None else section
    if not isinstance(section, dict):
        raise ScenarioError("'adapter' must be a mapping")
    base = AdapterIdentity()
    return AdapterIdentity(
        identity=str(section.get("identity", base.identity)),
        device_description=str(section.get("device_description", base.device_description)),
        protocol=str(section.get("protocol", base.protocol)),
        protocol_number=str(section.get("protocol_number", base.protocol_number)),
        battery_voltage=float(section.get("battery_voltage", base.battery_voltage)),
    )


def parse_scenario(document: object, profile: Profile) -> Scenario:
    """Build and validate a scenario against ``profile``."""
    if not isinstance(document, dict):
        raise ScenarioError("scenario must be a YAML mapping")
    if document.get("schema") != SCHEMA_VERSION:
        raise ScenarioError(f"'schema' must be {SCHEMA_VERSION}")
    if document.get("synthetic") is not True:
        raise ScenarioError("'synthetic: true' is required; scenarios are never OEM evidence")
    declared = document.get("profile")
    if declared is not None and str(declared) != profile.vehicle_id:
        raise ScenarioError(f"scenario targets profile {declared!r}, loaded {profile.vehicle_id!r}")
    sample_period_ms = _int(document.get("sample_period_ms", 100), "sample_period_ms")
    if sample_period_ms < 10:
        raise ScenarioError("sample_period_ms must be >= 10")
    defaults = _parse_signals(document.get("defaults"), "defaults")
    phases = _parse_phases(document.get("phases"), defaults, "scenario")
    scenario = Scenario(
        profile_id=profile.vehicle_id,
        description=str(document.get("description", "")),
        seed=_int(document.get("seed", 0), "seed"),
        sample_period_ms=sample_period_ms,
        loop=bool(document.get("loop", True)),
        adapter=_parse_adapter(document.get("adapter")),
        ecu=_parse_ecu(document.get("ecu")),
        stored_dtcs=_parse_dtcs(document.get("stored_dtcs"), "stored_dtcs"),
        pending_dtcs=_parse_dtcs(document.get("pending_dtcs"), "pending_dtcs"),
        phases=phases,
        pids=tuple(sorted({pid for phase in phases for pid in phase.signals})),
    )
    validate_against_profile(scenario, profile)
    return scenario


def validate_against_profile(scenario: Scenario, profile: Profile) -> None:
    """Every signal must name a profile PID and be encodable within [min, max]."""
    for phase in scenario.phases:
        for pid, signal in phase.signals.items():
            where = f"phase {phase.name!r} PID {pid}"
            if pid not in profile.pids:
                raise ScenarioError(f"{where}: not defined in profile {profile.vehicle_id}")
            if signal.no_data:
                continue
            spec = profile.pids[pid]
            length = len(signal.raw) if signal.raw is not None else spec.codec.byte_length
            if length + len(signal.suffix) > _MAX_DATA_BYTES:
                raise ScenarioError(f"{where}: more than {_MAX_DATA_BYTES} data bytes")
            if signal.raw is not None:
                if len(signal.raw) != spec.codec.byte_length:
                    raise ScenarioError(
                        f"{where}: raw has {len(signal.raw)} byte(s), "
                        f"formula needs {spec.codec.byte_length}"
                    )
                continue
            if not spec.codec.invertible:
                raise ScenarioError(
                    f"{where}: formula {spec.formula!r} is not invertible; give 'raw' bytes"
                )
            ends = (signal.value, signal.value if signal.end is None else signal.end)
            low, high = min(ends) - signal.noise, max(ends) + signal.noise
            if low < spec.minimum - 1e-9 or high > spec.maximum + 1e-9:
                raise ScenarioError(
                    f"{where}: {low:g}..{high:g} {spec.unit} outside profile range "
                    f"{spec.minimum:g}..{spec.maximum:g}"
                )


def load_scenario(path: Union[str, Path], profile: Profile) -> Scenario:
    """Load ``scenario.yaml`` and validate it against ``profile``."""
    file = Path(path)
    try:
        with file.open("r", encoding="utf-8") as handle:
            document = yaml.safe_load(handle)
    except OSError as exc:
        raise ScenarioError(f"cannot read scenario {file}: {exc}") from exc
    except yaml.YAMLError as exc:
        raise ScenarioError(f"invalid YAML in scenario {file}: {exc}") from exc
    return parse_scenario(document, profile)
