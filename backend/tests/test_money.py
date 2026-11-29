"""Tests for the shared minor-unit division helper."""

from app.core.money import divide_rounding_half_away


def test_divide_rounding_half_away_is_symmetric_and_exact() -> None:
    assert divide_rounding_half_away(3, 2) == 2  # 1.5 → 2
    assert divide_rounding_half_away(-3, 2) == -2  # −1.5 → −2
    assert divide_rounding_half_away(1, 2) == 1  # 0.5 → 1
    assert divide_rounding_half_away(-1, 2) == -1  # −0.5 → −1
    assert divide_rounding_half_away(31, 3) == 10  # 10.33 → 10
    assert divide_rounding_half_away(32, 3) == 11  # 10.67 → 11
    assert divide_rounding_half_away(-32, 3) == -11
    assert divide_rounding_half_away(-31, 3) == -10
    big = 2**53 + 1  # a float would round this off
    assert divide_rounding_half_away(big * 2, 2) == big
