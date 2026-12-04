"""Profile loader tests (T-PROD-110)."""

import pytest

from vsim.profile import ProfileError, load_profile, parse_profile


def test_loads_shipped_profiles(profile_dir):
    for name in ("bmw_m140i", "lada_niva", "chevrolet_lacetti"):
        profile = load_profile(profile_dir / f"{name}.yaml")
        assert profile.vehicle_id == name
        assert profile.pids
        assert profile.get("0C").codec.byte_length == 2


def test_bmw_has_extended_pids(profile_dir):
    profile = load_profile(profile_dir / "bmw_m140i.yaml")
    assert [p.pid for p in profile.extended()] == ["2C01", "2C02", "2C04", "2C05"]
    assert all(p.mode == 0x22 for p in profile.extended())
    assert profile.get("2c01").pid_bytes == b"\x2c\x01"
    assert profile.get("0C").mode == 0x01


def test_lada_pid_01_is_not_invertible(profile_dir):
    assert not load_profile(profile_dir / "lada_niva.yaml").get("01").codec.invertible


def test_unknown_pid(profile_dir):
    with pytest.raises(ProfileError, match="not defined"):
        load_profile(profile_dir / "bmw_m140i.yaml").get("FF")


def test_missing_file(tmp_path):
    with pytest.raises(ProfileError, match="cannot read"):
        load_profile(tmp_path / "absent.yaml")


def test_invalid_yaml(tmp_path):
    bad = tmp_path / "bad.yaml"
    bad.write_text("a: [unclosed", encoding="utf-8")
    with pytest.raises(ProfileError, match="invalid YAML"):
        load_profile(bad)


@pytest.mark.parametrize(
    "document",
    [
        None,
        {"vehicle": {}},
        {"vehicle": {}, "pids": {"standard": ["nope"]}},
        {"vehicle": {}, "pids": {"standard": [{"pid": "0C"}]}},
        {"vehicle": {}, "pids": {"standard": [{"pid": "ZZ", "formula": "A"}]}},
        {"vehicle": {}, "pids": {"standard": [{"pid": "0C", "formula": "A+"}]}},
        {"vehicle": {}, "pids": {"standard": [{"pid": "2C01", "formula": "A"}]}},
        {"vehicle": {}, "pids": {"extended": [{"pid": "0C", "formula": "A"}]}},
        {
            "vehicle": {},
            "pids": {"standard": [{"pid": "0C", "formula": "A"}, {"pid": "0c", "formula": "A"}]},
        },
    ],
)
def test_invalid_documents(document):
    with pytest.raises(ProfileError):
        parse_profile(document, "x")


def test_defaults():
    profile = parse_profile(
        {"vehicle": {"name": "T"}, "pids": {"standard": [{"pid": "0c", "formula": "A"}]}}, "t"
    )
    spec = profile.get("0C")
    assert (spec.minimum, spec.maximum, spec.unit, spec.name) == (0.0, 255.0, "", "0C")
    assert profile.protocol == "auto"
    assert profile.year == 0
