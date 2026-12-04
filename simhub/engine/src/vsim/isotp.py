"""ISO 15765-2 single-frame helpers (classic CAN, 8-byte frames).

Only single frames are needed: every OBD-II request and response used by the
simulator fits in 7 payload bytes (enforced by scenario validation).
"""

from __future__ import annotations

from typing import Optional

PAD_BYTE = 0xAA  # common ECU padding value for unused frame bytes
MAX_SINGLE_PAYLOAD = 7


def encode_single(payload: bytes) -> bytes:
    """Wrap ``payload`` in a padded 8-byte single frame."""
    if not 1 <= len(payload) <= MAX_SINGLE_PAYLOAD:
        raise ValueError(f"single frame payload must be 1..7 bytes, got {len(payload)}")
    padding = bytes([PAD_BYTE]) * (MAX_SINGLE_PAYLOAD - len(payload))
    return bytes([len(payload)]) + payload + padding


def decode_single(data: bytes) -> Optional[bytes]:
    """Return the payload of a single frame, or None if the frame is not one."""
    if not data or data[0] & 0xF0 != 0:
        return None
    length = data[0] & 0x0F
    if length == 0 or length > MAX_SINGLE_PAYLOAD or len(data) < length + 1:
        return None
    return bytes(data[1 : 1 + length])
