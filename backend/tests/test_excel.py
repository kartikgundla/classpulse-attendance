from io import BytesIO

from openpyxl import load_workbook

from app.services.reports.excel import build


def test_workbook_sheets_and_values():
    session = {"session_date": "2026-12-01", "period_label": "1", "subject_id": "s",
               "session_type": "lecture", "batch_id": None, "counting_units": 1,
               "status": "submitted"}
    data = {
        "students": [{"id": "a", "roll_number": "1", "full_name": "=1+1"}],
        "sessions": [session | {"id": "x"}, session | {"id": "y"}],
        "records": [{"session_id": "x", "student_id": "a", "status": "present"},
                    {"session_id": "y", "student_id": "a", "status": "absent"}],
        "subjects": [{"id": "s", "name": "Maths"}],
        "batches": [],
        "policy": {"late_credit": 1, "excused_policy": "exclude"},
        "threshold": 75.0,
    }
    book = load_workbook(BytesIO(build("Title", data)))
    assert len(book.sheetnames) == 9
    summary = book["Class Summary"]
    assert summary["B3"].data_type == "s"
    assert summary.cell(3, summary.max_column).value == 50
    assert book["Low Attendance"].max_row == 3