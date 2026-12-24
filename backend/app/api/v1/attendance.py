from datetime import date
from typing import Annotated, Any, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import Field
from supabase import Client

from app.api.v1.classes import Db, Input, run
from app.core.security import AuthenticatedUser
from app.dependencies.auth import get_current_user, require_cr_or_assistant, require_primary_cr

router = APIRouter(tags=["attendance"])
take = [Depends(require_cr_or_assistant("take_attendance"))]
take = [Depends(require_cr_or_assistant("can_take_attendance"))]

class MemberIn(Input):
    student_id: UUID
    joined_on: date = Field(default_factory=date.today)


class SessionIn(Input):
    subject_id: UUID
    session_type: Literal["lecture", "practical"]
    batch_id: UUID | None = None
    session_date: date
    period_label: str = Field(min_length=1)
    counting_units: float = Field(1, gt=0, le=12)


class Mark(Input):
    student_id: UUID
    status: Literal["present", "absent", "late", "excused", "not_applicable"]


class SubmitIn(Input):
    records: list[Mark] = Field(min_length=1)
    idempotency_key: UUID


@router.post(
    "/classes/{class_id}/batches/{batch_id}/members",
    status_code=201,
    dependencies=[Depends(require_primary_cr)],
)
def add_member(class_id: UUID, batch_id: UUID, body: MemberIn, db: Db) -> Any:
    batch = db.table("practical_batches").select("id").eq("id", str(batch_id))
    if not run(batch.eq("class_id", str(class_id)).execute):
        raise HTTPException(404, "Batch not found.")
    row = body.model_dump(mode="json") | {"batch_id": str(batch_id)}
    return run(db.table("batch_memberships").insert(row).execute)[0]


@router.post("/classes/{class_id}/sessions", status_code=201, dependencies=take)
def create_session(
    class_id: UUID,
    body: SessionIn,
    db: Db,
    user: Annotated[AuthenticatedUser, Depends(get_current_user)],
) -> Any:
    if (body.session_type == "practical") != (body.batch_id is not None):
        raise HTTPException(422, "A batch is required for practicals only.")
    row = body.model_dump(mode="json")
    row |= {"class_id": str(class_id), "created_by": str(user.user_id)}
    return run(db.table("attendance_sessions").insert(row).execute)[0]


def eligible_students(db: Client, session_id: UUID) -> list[dict[str, Any]]:
    found = run(db.table("attendance_sessions").select("*").eq("id", str(session_id)).execute)
    if not found:
        raise HTTPException(404, "Session not found.")
    s = found[0]
    day = s["session_date"]
    q = db.table("students").select("id,roll_number,full_name,enrollment_effective_from")
    q = q.eq("class_id", s["class_id"]).eq("is_active", True).order("roll_number")
    students = [
        x for x in run(q.execute) if (x["enrollment_effective_from"] or day) <= day
    ]
    if s["batch_id"]:
        m = db.table("batch_memberships").select("student_id,joined_on,left_on")
        m = m.eq("batch_id", s["batch_id"]).eq("is_active", True)
        ids = {
            x["student_id"]
            for x in run(m.execute)
            if x["joined_on"] <= day <= (x["left_on"] or day)
        }
        students = [x for x in students if x["id"] in ids]
    return students


# RLS hides sessions and students from anyone who is not allowed to see them.
@router.get("/sessions/{session_id}/students")
def session_students(session_id: UUID, db: Db) -> Any:
    return eligible_students(db, session_id)


@router.post("/sessions/{session_id}/submit")
def submit(session_id: UUID, body: SubmitIn, db: Db) -> dict[str, int]:
    marked = [str(r.student_id) for r in body.records]
    expected = {s["id"] for s in eligible_students(db, session_id)}
    if len(marked) != len(set(marked)) or set(marked) != expected:
        raise HTTPException(422, "Mark every eligible student exactly once.")
    params = {"p_session_id": str(session_id)} | {
        f"p_{k}": v for k, v in body.model_dump(mode="json").items()
    }
    return {"count": run(db.rpc("submit_attendance_session", params).execute)}