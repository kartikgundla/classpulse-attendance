"""Phase 3: classes, students, subjects, batches. All queries run under the caller's RLS."""
from collections.abc import Callable
from typing import Annotated, Any
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from postgrest.exceptions import APIError
from pydantic import BaseModel, ConfigDict, Field, model_validator
from supabase import Client

from app.core.config import Settings, get_settings
from app.core.security import AuthenticatedUser
from app.core.supabase import create_user_scoped_client
from app.dependencies.auth import (
    get_current_user,
    require_class_member,
    require_cr_or_assistant,
    require_primary_cr,
)

router = APIRouter(tags=["classes"])
manage = [Depends(require_cr_or_assistant("can_manage_students"))]

def get_db(
    user: Annotated[AuthenticatedUser, Depends(get_current_user)],
    settings: Annotated[Settings, Depends(get_settings)],
) -> Client:
    return create_user_scoped_client(settings, user.access_token)


Db = Annotated[Client, Depends(get_db)]


class Input(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")


class ClassIn(Input):
    institution_name: str = Field(min_length=1)
    name: str = Field(min_length=1)
    department: str = Field(min_length=1)
    academic_year: str = Field(min_length=1)
    semester: str = Field(min_length=1)
    division: str | None = None
    attendance_threshold: float = Field(75, ge=0, le=100)
    timezone: str = "Asia/Kolkata"


class StudentIn(Input):
    roll_number: str = Field(min_length=1)
    full_name: str = Field(min_length=1)
    email: str | None = None
    enrollment_number: str | None = None


class SubjectIn(Input):
    name: str = Field(min_length=1)
    code: str = Field(min_length=1)
    has_lectures: bool = True
    has_practicals: bool = False

    @model_validator(mode="after")
    def needs_a_mode(self) -> "SubjectIn":
        if not (self.has_lectures or self.has_practicals):
            raise ValueError("A subject needs lectures, practicals or both.")
        return self


class BatchIn(Input):
    code: str = Field(min_length=1)
    name: str = Field(min_length=1)


def run(query: Callable[[], Any]) -> Any:
    try:
        return query().data
    except APIError as exc:
        if exc.code == "23505":
            raise HTTPException(409, "That record already exists.") from exc
        if exc.code == "42501":
            raise HTTPException(403, "Not allowed.") from exc
        raise HTTPException(400, "The database rejected the request.") from exc


def listing(db: Client, table: str, class_id: UUID, order: str) -> Any:
    q = db.table(table).select("*").eq("class_id", str(class_id)).order(order)
    return run(q.execute)


def add(db: Client, table: str, class_id: UUID, body: Input) -> Any:
    row = body.model_dump() | {"class_id": str(class_id)}
    return run(db.table(table).insert(row).execute)[0]


@router.get("/classes")
def list_classes(db: Db) -> Any:
    return run(db.table("classes").select("*").order("created_at").execute)


@router.post("/classes", status_code=201)
def create_class(body: ClassIn, db: Db) -> dict[str, Any]:
    params = {f"p_{k}": v for k, v in body.model_dump().items()}
    return {"id": run(db.rpc("create_class_with_owner", params).execute)}


staff = [Depends(require_cr_or_assistant())]
member = [Depends(require_class_member)]
owner = [Depends(require_primary_cr)]
manage = [Depends(require_cr_or_assistant("manage_students"))]


@router.get("/classes/{class_id}/students", dependencies=staff)
def list_students(class_id: UUID, db: Db) -> Any:
    return listing(db, "students", class_id, "roll_number")


@router.post("/classes/{class_id}/students", status_code=201, dependencies=manage)
def add_student(class_id: UUID, body: StudentIn, db: Db) -> Any:
    return add(db, "students", class_id, body)


@router.get("/classes/{class_id}/subjects", dependencies=member)
def list_subjects(class_id: UUID, db: Db) -> Any:
    return listing(db, "subjects", class_id, "name")


@router.post("/classes/{class_id}/subjects", status_code=201, dependencies=owner)
def add_subject(class_id: UUID, body: SubjectIn, db: Db) -> Any:
    return add(db, "subjects", class_id, body)


@router.get("/classes/{class_id}/batches", dependencies=member)
def list_batches(class_id: UUID, db: Db) -> Any:
    return listing(db, "practical_batches", class_id, "code")


@router.post("/classes/{class_id}/batches", status_code=201, dependencies=owner)
def add_batch(class_id: UUID, body: BatchIn, db: Db) -> Any:
    return add(db, "practical_batches", class_id, body)