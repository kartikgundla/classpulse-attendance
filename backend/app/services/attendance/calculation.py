from collections.abc import Iterable
from decimal import ROUND_HALF_UP, Decimal


def percentage(
    records: Iterable[tuple[str, Decimal]],
    late_credit: Decimal = Decimal("1"),
    excused_policy: str = "exclude",
) -> Decimal | None:
    """records = (status, counting_units) from submitted or locked sessions only."""
    attended = eligible = Decimal("0")
    for status, units in records:
        if status == "not_applicable" or (status == "excused" and excused_policy == "exclude"):
            continue
        eligible += units
        if status == "present" or (status == "excused" and excused_policy == "count_as_present"):
            attended += units
        elif status == "late":
            attended += units * late_credit
    if not eligible:
        return None  # shown as N/A
    return (attended * 100 / eligible).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)