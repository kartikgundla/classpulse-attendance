from decimal import Decimal

from app.services.attendance.calculation import percentage

ONE = Decimal("1")


def test_no_eligible_sessions_is_none():
    assert percentage([]) is None
    assert percentage([("excused", ONE), ("not_applicable", ONE)]) is None


def test_weighted_units_and_late_credit():
    records = [("present", Decimal("2")), ("late", ONE), ("absent", ONE)]
    assert percentage(records) == Decimal("75.00")
    assert percentage(records, late_credit=Decimal("0")) == Decimal("50.00")