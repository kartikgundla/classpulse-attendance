from datetime import UTC, date, datetime
from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response

from app.api.v1.classes import Db, run
from app.dependencies.auth import require_cr_or_assistant
from app.services.reports.excel import build

router = APIRouter(tags=["reports"])
XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


def fetch(make: Any) -> list[dict[str, Any]]:
    """Read every page: Supabase returns at most 1000 rows per request."""
    rows: list[dict[str, Any]] = []
    while page := run(make().order("id").range(len(rows), len(rows) + 999).execute):
        rows += page
    return rows


@router.get(
    "/classes/{class_id}/reports/export",
    dependencies=[Depends(require_cr_or_assistant("can_export_reports"))],
)
def export(
    class_id: UUID,
    db: Db,
    start: date | None = None,
    end: date | None = None,
    subject_id: UUID | None = None,
    batch_id: UUID | None = None,
    student_id: UUID | None = None,
) -> Response:
    cid = str(class_id)

    def table(name: str, columns: str = "*") -> Any:
        return db.table(name).select(columns).eq("class_id", cid)

    def session_query() -> Any:
        q = table("attendance_sessions").in_("status", ["submitted", "locked"])
        if start:
            q = q.gte("session_date", start.isoformat())
        if end:
            q = q.lte("session_date", end.isoformat())
        if subject_id:
            q = q.eq("subject_id", str(subject_id))
        if batch_id:
            q = q.eq("batch_id", str(batch_id))
        return q

    found = run(table("attendance_policies").execute)
    klass = run(db.table("classes").select("*").eq("id", cid).execute)
    if not klass:
        raise HTTPException(404, "Class not found.")
    c = klass[0]
    students = fetch(lambda: table("students"))
    if student_id:
        students = [s for s in students if s["id"] == str(student_id)]
    students.sort(key=lambda s: (len(s["roll_number"]), s["roll_number"]))
    sessions = fetch(session_query)
    sessions.sort(key=lambda s: (s["session_date"], s["period_label"]))
    ids = [s["id"] for s in sessions]
    records: list[dict[str, Any]] = []
    for i in range(0, len(ids), 100):
        chunk = ids[i : i + 100]
        records += fetch(
            lambda c=chunk: db.table("attendance_records").select("*").in_("session_id", c)
        )
    title = (
        f"{c['institution_name']} | {c['name']} | {c['semester']} | {c['academic_year']} | "
        f"{start or 'start'} to {end or 'today'} | exported {datetime.now(UTC):%Y-%m-%d %H:%M} UTC"
    )
    content = build(title, {
        "students": students,
        "sessions": sessions,
        "records": records,
        "subjects": fetch(lambda: table("subjects")),
        "batches": fetch(lambda: table("practical_batches")),
        "policy": found[0] if found else {"late_credit": 1, "excused_policy": "exclude"},
        "threshold": float(c["attendance_threshold"]),
    })
    headers = {"Content-Disposition": 'attachment; filename="attendance.xlsx"'}
    return Response(content, media_type=XLSX, headers=headers)