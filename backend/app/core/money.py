"""Integer arithmetic on money in minor units, shared by every feature that divides an amount."""

#: The largest magnitude a single money amount may have in a payload, in minor units
#: (10^15 cents is ten trillion euros). Far past any real figure, and far enough under
#: SQLite's 2^63 - 1 that a sum of such amounts cannot overflow in practice.
MAX_AMOUNT_MINOR = 10**15


def divide_rounding_half_away(numerator: int, denominator: int) -> int:
    """``numerator / denominator`` rounded to the nearest minor unit, halves away from zero.

    Integer arithmetic throughout: money stays an integer even when the quotient isn't, and no
    float ever holds the total. Away from zero rather than Python's banker's rounding so the
    rule is symmetric in the sign: an outflow and an inflow of the same size come out at the
    same magnitude, which they would not if ties broke toward even.

    ``denominator`` must be positive.
    """
    magnitude = (abs(numerator) * 2 + denominator) // (denominator * 2)
    return -magnitude if numerator < 0 else magnitude
