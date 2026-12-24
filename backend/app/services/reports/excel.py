from decimal import Decimal
from io import BytesIO
from typing import Any

from openpyxl import Workbook
from openpyxl.formatting.rule import CellIsRule
from openpyxl.styles import Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

from app.services.attendance.calculation import percentage

Row = dict[str, Any]
CODES = {"present": "P", "absent": "A", "late": "L", "excused": "E", "not_applicable": "N/A"}
STATS = ["Conducted", "Present", "Late", "Absent", "Percentage"]


def build(title: str, data: Row) -> bytes:
    students, sessions = data["students"], data["sessions"]
    marks = {(r["session_id"], r["student_id"]): r["status"] for r in data["records"]}
    policy = data["policy"]
    credit, excused = Decimal(str(policy["late_credit"])), policy["excused_policy"]
    subjects = {s["id"]: s["name"] for s in data["subjects"]}
    batches = {b["id"]: b["name"] for b in data["batches"]}

    def stats(student: Row, chosen: list[Row]) -> list[Any]:
        got = [
            (marks[s["id"], student["id"]], Decimal(str(s["counting_units"])))
            for s in chosen
            if (s["id"], student["id"]) in marks
        ]
        units = {k: sum(u for st, u in got if st == k) for k in CODES}
        total = sum(u for _, u in got) - units["not_applicable"]
        if excused == "exclude":
            total -= units["excused"]
        pct = percentage(got, credit, excused)
        return [total, units["present"], units["late"], units["absent"],
                "N/A" if pct is None else float(pct)]

    book = Workbook()
    book.remove(book.active)

    def sheet(name: str, header: list[str], rows: list[list[Any]]) -> None:
        ws = book.create_sheet(name)
        ws.append([title])
        ws.append(header)
        for row in rows:
            ws.append(row)
        edge = Side(style="thin")
        for row in ws.iter_rows(min_row=2):
            for cell in row:
                cell.border = Border(left=edge, right=edge, top=edge, bottom=edge)
                if isinstance(cell.value, str):
                    cell.data_type = "s"  # never treat names as formulas
        for cell in (*ws[1], *ws[2]):
            cell.font = Font(bold=True)
        for i, head in enumerate(header, 1):
            letter = get_column_letter(i)
            ws.column_dimensions[letter].width = max(14, len(head) + 2)
            if "Percentage" in head and rows:
                ws.conditional_formatting.add(
                    f"{letter}3:{letter}{len(rows) + 2}",
                    CellIsRule(operator="lessThan", formula=[str(data["threshold"])],
                               fill=PatternFill("solid", fgColor="FFC7CE")),
                )
        ws.freeze_panes = "C3"
        ws.auto_filter.ref = f"A2:{get_column_letter(len(header))}{len(rows) + 2}"
        ws.print_title_rows = "1:2"
        ws.page_setup.orientation = "landscape"
        ws.sheet_properties.pageSetUpPr.fitToPage = True
        ws.page_setup.fitToHeight = 0

    who = ["Roll Number", "Student Name"]

    def ident(s: Row) -> list[Any]:
        return [s["roll_number"], s["full_name"]]

    def of(key: str, value: str) -> list[Row]:
        return [s for s in sessions if s[key] == value]

    lectures, practicals = of("session_type", "lecture"), of("session_type", "practical")
    summary = [f"{kind} {x}" for kind in ("Lecture", "Practical", "Overall") for x in STATS]
    sheet("Class Summary", who + summary, [
        ident(s) + stats(s, lectures) + stats(s, practicals) + stats(s, sessions)
        for s in students
    ])
    for name, chosen in (("Lecture Attendance", lectures), ("Practical Attendance", practicals)):
        dates = [
            f"{x['session_date']} {x['period_label']} {subjects.get(x['subject_id'], '')}"
            for x in chosen
        ]
        sheet(name, who + dates + STATS, [
            ident(s)
            + [CODES.get(marks.get((x["id"], s["id"]), "not_applicable")) for x in chosen]
            + stats(s, chosen)
            for s in students
        ])
    for name, label, key, names in (
        ("Subject Summary", "Subject", "subject_id", subjects),
        ("Batch Summary", "Batch", "batch_id", batches),
    ):
        sheet(name, [*who, label, *STATS], [
            [*ident(s), text, *stats(s, of(key, ref))]
            for ref, text in names.items()
            for s in students
            if stats(s, of(key, ref))[0]
        ])
    sheet("Student-wise Summary", [*who, "Subject", "Type", *STATS], [
        [*ident(s), text, kind, *got]
        for s in students
        for ref, text in subjects.items()
        for kind in ("lecture", "practical")
        if (got := stats(s, [x for x in of("subject_id", ref) if x["session_type"] == kind]))[0]
    ])
    months = sorted({s["session_date"][:7] for s in sessions})
    sheet("Monthly Summary", [*who, "Month", *STATS], [
        [*ident(s), m, *stats(s, [x for x in sessions if x["session_date"].startswith(m)])]
        for s in students
        for m in months
    ])
    sheet("Low Attendance", [*who, *STATS], [
        ident(s) + got
        for s in students
        if (got := stats(s, sessions))[-1] != "N/A" and got[-1] < data["threshold"]
    ])
    sheet("Session Register", ["Date", "Period", "Subject", "Type", "Batch", "Units", "Status"], [
        [x["session_date"], x["period_label"], subjects.get(x["subject_id"]), x["session_type"],
         batches.get(x["batch_id"]), x["counting_units"], x["status"]]
        for x in sessions
    ])
    out = BytesIO()
    book.save(out)
    return out.getvalue()