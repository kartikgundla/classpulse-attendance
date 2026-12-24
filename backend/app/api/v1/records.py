from decimal import Decimal
from typing import Annotated, Any, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException

from app.api.v1.classes import Db, run
from app.core.security import AuthenticatedUser
from app.dependencies.auth import get_current_user, require_class_member
from app.services.attendance.calculation import percentage

router = APIRouter(tags=["records"])

# action: (allowed current statuses, new status)
MOVES = {
    "lock": (["submitted"], "locked"),
    "reopen": (["submitted", "locked"], "open"),
    "cancel": (["draft", "open", "submitted"], "cancelled"),
}


@router.post("/sessions/{session_id}/status/{action}")
def change_status(session_id: UUID, action: Literal["lock", "reopen", "cancel"], db: Db) -> Any:
    allowed, new = MOVES[action]
    q = db.table("attendance_sessions").update({"status": new})
    rows = run(q.eq("id", str(session_id)).in_("status", allowed).execute)
    if not rows:  # wrong status, or RLS blocked the caller
        raise HTTPException(409, "This session cannot be changed that way.")
    return rows[0]


@router.get("/sessions/{session_id}/attendance")
def session_records(session_id: UUID, db: Db) -> Any:
    q = db.table("attendance_records").select("student_id,status")
    return run(q.eq("session_id", str(session_id)).execute)


@router.get("/me/attendance", dependencies=[Depends(require_class_member)])
def my_attendance(
    class_id: UUID,
    db: Db,
    user: Annotated[AuthenticatedUser, Depends(get_current_user)],
) -> Any:
    q = db.table("attendance_records").select(
        "status,session_id,attendance_sessions!inner(subject_id,session_type,session_date,"
        "counting_units,status)"
    )
    me = run(q.eq("user_id", str(user.user_id)).execute)
    if not me:
        raise HTTPException(404, "No student record is linked to this account.")
    q = db.table("attendance_records").select(
        "status,attendance_sessions!inner(subject_id,session_type,session_date,"
        "counting_units,status)"
    )
    q = q.eq("student_id", me[0]["id"])
    rows = run(q.in_("attendance_sessions.status", ["submitted", "locked"]).execute)
    q = db.table("attendance_policies").select("late_credit,excused_policy")
    found = run(q.eq("class_id", str(class_id)).execute)
    policy = found[0] if found else {"late_credit": 1, "excused_policy": "exclude"}

    def total(items: list[dict[str, Any]]) -> Decimal | None:
        return percentage(
            [(r["status"], Decimal(str(r["attendance_sessions"]["counting_units"])))
             for r in items],
            Decimal(str(policy["late_credit"])),
            policy["excused_policy"],
        )

        # add above "groups: ..."
    def month(r: dict[str, Any]) -> str:
        return r["attendance_sessions"]["session_date"][:7]

    # add inside the returned dict, after "overall"
        "months": [
            {"month": m, "percentage": total([r for r in rows if month(r) == m])}
            for m in sorted({month(r) for r in rows})
        ]
        
    groups: dict[tuple[str, str], list[dict[str, Any]]] = {}
    for row in rows:
        s = row["attendance_sessions"]
        groups.setdefault((s["subject_id"], s["session_type"]), []).append(row)
    return {
        "overall": total(rows),
        "subjects": [
            {"subject_id": k[0], "type": k[1], "percentage": total(v)} for k, v in groups.items()
        ],
        "history": [
            {
                "session_id": r["session_id"],
                "date": r["attendance_sessions"]["session_date"],
                "status": r["status"],
            }
            for r in rows
        ],
    }