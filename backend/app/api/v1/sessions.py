from typing import Annotated, Any
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException

from app.api.v1.attendance import Mark, eligible_students
from app.api.v1.classes import Db, run
from app.core.security import AuthenticatedUser
from app.dependencies.auth import get_current_user, require_cr_or_assistant

router = APIRouter(tags=["sessions"])


@router.get("/classes/{class_id}/sessions", dependencies=[Depends(require_cr_or_assistant())])
def list_sessions(class_id: UUID, db: Db) -> Any:
    q = db.table("attendance_sessions").select("*").eq("class_id", str(class_id))
    return run(q.order("session_date", desc=True).limit(100).execute)


@router.put("/sessions/{session_id}/attendance")
def save_draft(
    session_id: UUID,
    records: list[Mark],
    db: Db,
    user: Annotated[AuthenticatedUser, Depends(get_current_user)],
) -> dict[str, int]:
    allowed = {s["id"] for s in eligible_students(db, session_id)}
    if not records or any(str(r.student_id) not in allowed for r in records):
        raise HTTPException(422, "Only eligible students can be marked.")
    rows = [
        r.model_dump(mode="json")
        | {"session_id": str(session_id), "marked_by": str(user.user_id)}
        for r in records
    ]  # RLS allows this only for staff who may take attendance
    q = db.table("attendance_records").upsert(rows, on_conflict="session_id,student_id")
    return {"count": len(run(q.execute))}