"""Diagnostic trouble code encoding (SAE J2012 two-byte form).

Matches ``frontend/lib/core/utils/dtc_parser.dart``: the top two bits of byte 1
select P/C/B/U, the next two bits and the low nibble of byte 1 give digits 2 and
3, and byte 2 gives digits 4 and 5. For example ``P0300`` is ``03 00``.
"""

from __future__ import annotations

import re
from typing import Iterable, List, Tuple

CATEGORIES = "PCBU"
_DTC_PATTERN = re.compile(r"^[PCBU][0-3][0-9A-F]{3}$")


def encode_dtc(code: str) -> bytes:
    """Encode a five-character DTC such as ``P0300`` into two bytes."""
    text = code.upper()
    if not _DTC_PATTERN.match(text):
        raise ValueError(f"invalid DTC {code!r}")
    category = CATEGORIES.index(text[0])
    first = (category << 6) | (int(text[1]) << 4) | int(text[2], 16)
    second = (int(text[3], 16) << 4) | int(text[4], 16)
    return bytes([first, second])


def decode_dtc(pair: Tuple[int, int]) -> str:
    """Decode two bytes into a DTC string (inverse of :func:`encode_dtc`)."""
    first, second = pair
    return (
        CATEGORIES[(first >> 6) & 0x03]
        + str((first >> 4) & 0x03)
        + format(first & 0x0F, "X")
        + format((second >> 4) & 0x0F, "X")
        + format(second & 0x0F, "X")
    )


def encode_dtcs(codes: Iterable[str]) -> List[int]:
    """Concatenate the encoded pairs for ``codes`` as a flat byte list."""
    out: List[int] = []
    for code in codes:
        out.extend(encode_dtc(code))
    return out
