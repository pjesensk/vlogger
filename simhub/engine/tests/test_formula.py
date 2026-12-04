"""Formula parser/inverter tests (T-PROD-110, FR-PROD-011).

Expected values for the decode cases are the same ones asserted by the frontend's
``pid_parser_test.dart`` so both decoders are pinned to identical behaviour.
"""

import pytest

from vsim.formula import FormulaError, NonInvertibleFormulaError, compile_formula

FRONTEND_CASES = [
    ("A", [100], 100.0),
    ("A-40", [90], 50.0),
    ("((A*256)+B)/4", [0x1A, 0xF8], 1726.0),
    ("(A*100)/255", [128], 50.196),
    ("((A*256)+B)/1000", [0x37, 0xDC], 14.3),
    ("(A/2)-64", [140], 6.0),
    ("((A*256)+B)*0.1", [7, 208], 200.0),
    ("((A*256)+B)*0.1-100", [4, 76], 10.0),
    ("((A*256)+B)/100", [1, 244], 5.0),
    ("A/0", [100], 0.0),
    ("((A*256)+B)/4", [26], 1664.0),
]


@pytest.mark.parametrize(("formula", "data", "expected"), FRONTEND_CASES)
def test_decode_matches_frontend(formula, data, expected):
    assert compile_formula(formula).decode(data) == pytest.approx(expected, abs=0.1)


@pytest.mark.parametrize(
    ("formula", "length"),
    [
        ("A", 1),
        ("A-40", 1),
        ("(A*100)/255", 1),
        ("(A/2)-64", 1),
        ("(A-128)*100/128", 1),
        ("A/200", 1),
        ("((A*256)+B)/4", 2),
        ("((A*256)+B)/1000", 2),
        ("((A*256)+B)*0.1-100", 2),
        ("(A*256)+B", 2),
    ],
)
def test_byte_length_and_invertibility(formula, length):
    codec = compile_formula(formula)
    assert codec.byte_length == length
    assert codec.invertible


@pytest.mark.parametrize(
    ("formula", "value"),
    [
        ("A-40", 90.0),
        ("((A*256)+B)/4", 3000.0),
        ("((A*256)+B)/1000", 14.2),
        ("(A*100)/255", 55.0),
        ("(A-128)*100/128", -12.5),
        ("((A*256)+B)*0.1-100", 85.0),
    ],
)
def test_roundtrip_within_one_step(formula, value):
    codec = compile_formula(formula)
    decoded = codec.decode(list(codec.encode(value)))
    assert abs(decoded - value) <= codec.resolution / 2 + 1e-9


def test_encode_clamps_to_byte_range():
    codec = compile_formula("A-40")
    assert codec.encode(10_000) == b"\xff"
    assert codec.encode(-10_000) == b"\x00"


def test_modulo_is_not_invertible():
    codec = compile_formula("A%128")
    assert not codec.invertible
    assert codec.decode([0x85]) == 5.0
    with pytest.raises(NonInvertibleFormulaError):
        codec.encode(5)


def test_modulo_by_zero_is_zero():
    assert compile_formula("A%0").decode([9]) == 0.0


def test_unary_minus():
    assert compile_formula("-A+10").decode([4]) == 6.0


@pytest.mark.parametrize("bad", ["", "A+", "((A)", "A$2", "1..2*A", "A B"])
def test_invalid_formulas(bad):
    with pytest.raises(FormulaError):
        compile_formula(bad)


def test_formula_without_variables_is_constant_not_invertible():
    codec = compile_formula("42")
    assert codec.decode([1]) == 42.0
    assert not codec.invertible


def test_compile_is_cached():
    assert compile_formula("A-40") is compile_formula("A-40")
