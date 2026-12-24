from typing import Annotated, Any, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import Field

from app.api.v1.classes import Db, Input, run
from app.core.security import AuthenticatedUser
from app.dependencies.auth import get_current_user

router = APIRouter(tags=["corrections"])


class RequestIn(Input):
    session_id: UUID
    requested_status: Literal["present", "late", "excused"]
    reason: str = Field(min_length=5, max_length=500)


class ReviewIn(Input):
    decision: Literal["approved", "rejected"]
    note: str | None = None


@router.post("/corrections", status_code=201)
def create(
    body: RequestIn, db: Db, user: Annotated[AuthenticatedUser, Depends(get_current_user)]
) -> Any:
    sid = str(body.session_id)
    q = db.table("attendance_sessions").select("class_id,status").eq("id", sid)
    session = run(q.execute)
    if not session or session[0]["status"] not in ("submitted", "locked"):
        raise HTTPException(404, "No final attendance found for that session.")
    class_id = session[0]["class_id"]
    q = db.table("students").select("id").eq("class_id", class_id)
    me = run(q.eq("user_id", str(user.user_id)).execute)
    if not me:
        raise HTTPException(403, "Only the student can request a correction.")
    q = db.table("attendance_records").select("status").eq("session_id", sid)
    record = run(q.eq("student_id", me[0]["id"]).execute)
    if not record:
        raise HTTPException(404, "You have no record in that session.")
    row = body.model_dump(mode="json") | {
        "class_id": class_id,
        "student_id": me[0]["id"],
        "existing_status": record[0]["status"],
    }
    return run(db.table("correction_requests").insert(row).execute)[0]


@router.get("/corrections")
def list_requests(db: Db) -> Any:  # RLS: students see their own, CRs see their class
    q = db.table("correction_requests").select("*").order("created_at", desc=True)
    return run(q.execute)


@router.patch("/corrections/{request_id}")
def review(request_id: UUID, body: ReviewIn, db: Db) -> dict[str, str]:
    params = {
        "p_request_id": str(request_id),
        "p_decision": body.decision,
        "p_reviewer_note": body.note,
    }
    run(db.rpc("review_correction_request", params).execute)  # RPC allows primary CR only
    return {"status": body.decision}