"""PID formula evaluation and inversion.

The grammar and semantics mirror the frontend decoder
(``frontend/lib/core/utils/pid_parser.dart``) so a value encoded here decodes to
the same number on the phone (FR-PROD-011):

* operators ``+ - * / %`` with usual precedence, parentheses, unary minus;
* variables ``A`` to ``D`` bound to response data bytes 0 to 3;
* division or modulo by zero yields ``0`` (frontend behaviour).

Encoding inverts the formula numerically. A formula is invertible when it is an
affine function of the big-endian integer formed by the bytes it uses (true for
``A-40``, ``((A*256)+B)/4``, ``(A-128)*100/128`` and similar). Anything else (for
example ``A%128``) raises :class:`NonInvertibleFormulaError`; the scenario must
then supply raw bytes explicitly.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Callable, Dict, List, Optional, Sequence, Tuple

VARIABLES = "ABCD"


class FormulaError(ValueError):
    """The formula cannot be parsed."""


class NonInvertibleFormulaError(ValueError):
    """The formula is not affine in its raw bytes and needs a raw override."""


Node = Callable[[Sequence[float]], float]


class _Parser:
    def __init__(self, text: str) -> None:
        self._text = text.replace(" ", "").upper()
        self._pos = 0
        self.variables: set = set()

    def parse(self) -> Node:
        if not self._text:
            raise FormulaError("empty formula")
        node = self._add_sub()
        if self._pos != len(self._text):
            raise FormulaError(f"unexpected {self._text[self._pos]!r} at {self._pos}")
        return node

    def _peek(self) -> str:
        return self._text[self._pos] if self._pos < len(self._text) else ""

    def _add_sub(self) -> Node:
        left = self._mul_div()
        while self._peek() in ("+", "-"):
            op = self._peek()
            self._pos += 1
            left = _binary(op, left, self._mul_div())
        return left

    def _mul_div(self) -> Node:
        left = self._unary()
        while self._peek() in ("*", "/", "%"):
            op = self._peek()
            self._pos += 1
            left = _binary(op, left, self._unary())
        return left

    def _unary(self) -> Node:
        if self._peek() == "-":
            self._pos += 1
            inner = self._primary()
            return lambda v: -inner(v)
        return self._primary()

    def _primary(self) -> Node:
        ch = self._peek()
        if ch == "(":
            self._pos += 1
            node = self._add_sub()
            if self._peek() != ")":
                raise FormulaError("missing ')'")
            self._pos += 1
            return node
        if ch and ch in VARIABLES:
            self._pos += 1
            index = VARIABLES.index(ch)
            self.variables.add(index)
            return lambda v: v[index]
        return self._number()

    def _number(self) -> Node:
        start = self._pos
        while self._peek() and (self._peek().isdigit() or self._peek() == "."):
            self._pos += 1
        literal = self._text[start : self._pos]
        if not literal:
            raise FormulaError(f"expected number at {start} in {self._text!r}")
        try:
            value = float(literal)
        except ValueError as exc:
            raise FormulaError(f"bad number {literal!r}") from exc
        return lambda _v: value


def _binary(op: str, left: Node, right: Node) -> Node:
    if op == "+":
        return lambda v: left(v) + right(v)
    if op == "-":
        return lambda v: left(v) - right(v)
    if op == "*":
        return lambda v: left(v) * right(v)

    def divide_or_modulo(v: Sequence[float]) -> float:
        denominator = right(v)
        if denominator == 0:
            return 0.0
        if op == "/":
            return left(v) / denominator
        # Dart's num % is Euclidean (never negative).
        return left(v) % abs(denominator)

    return divide_or_modulo


@dataclass(frozen=True)
class Codec:
    """Decode raw bytes to a physical value and encode a value back to bytes."""

    formula: str
    byte_length: int
    node: Node
    affine: Optional[Tuple[float, float]]

    @property
    def invertible(self) -> bool:
        return self.affine is not None

    @property
    def resolution(self) -> float:
        """Physical value of one raw step (0 when not invertible)."""
        return abs(self.affine[0]) if self.affine else 0.0

    def decode(self, data: Sequence[int]) -> float:
        values = [float(data[i]) if i < len(data) else 0.0 for i in range(len(VARIABLES))]
        return self.node(values)

    def encode(self, value: float) -> bytes:
        """Encode ``value`` to the nearest raw bytes, clamped to the byte range."""
        if self.affine is None:
            raise NonInvertibleFormulaError(
                f"formula {self.formula!r} is not affine; supply a raw override"
            )
        slope, offset = self.affine
        maximum = (1 << (8 * self.byte_length)) - 1
        raw = round((value - offset) / slope)
        raw = min(max(raw, 0), maximum)
        return raw.to_bytes(self.byte_length, "big")


def _bytes_of(raw: int, length: int) -> List[float]:
    return [float(b) for b in raw.to_bytes(length, "big")] + [0.0] * (len(VARIABLES) - length)


def _affine_fit(node: Node, length: int) -> Optional[Tuple[float, float]]:
    maximum = (1 << (8 * length)) - 1

    def at(raw: int) -> float:
        return node(_bytes_of(raw, length))

    offset = at(0)
    slope = (at(maximum) - offset) / maximum
    if slope == 0:
        return None
    probes = {1, 2, 3, 127, 128, 129, 254, maximum // 3, maximum // 2, maximum - 1}
    if length > 1:
        probes |= {255, 256, 257, 511, 0x1234}
    for raw in sorted(p for p in probes if 0 <= p <= maximum):
        if not math.isclose(at(raw), slope * raw + offset, rel_tol=1e-9, abs_tol=1e-9):
            return None
    return slope, offset


_CACHE: Dict[str, Codec] = {}


def compile_formula(formula: str) -> Codec:
    """Parse ``formula`` once and return its codec."""
    cached = _CACHE.get(formula)
    if cached is not None:
        return cached
    parser = _Parser(formula)
    node = parser.parse()
    if parser.variables:
        length = max(parser.variables) + 1
        affine = _affine_fit(node, length)
    else:
        length, affine = 1, None
    codec = Codec(formula, length, node, affine)
    _CACHE[formula] = codec
    return codec
