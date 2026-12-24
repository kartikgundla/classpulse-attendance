from typing import Annotated
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends
from fastapi.testclient import TestClient

from app.core.security import AuthenticatedUser
from app.dependencies.auth import (
    get_current_user,
    get_membership_repository,
    require_cr_or_assistant,
    require_primary_cr,
)
from app.main import create_app
from app.schemas.auth import ClassMembershipContext

CLASS_A = uuid4()
CLASS_B = uuid4()

CR_A_USER = AuthenticatedUser(user_id=uuid4(), email="cr_a@example.invalid", access_token="tok-cr")
ASST_LIMITED_USER = AuthenticatedUser(
    user_id=uuid4(), email="asst@example.invalid", access_token="tok-asst"
)
STUDENT_USER = AuthenticatedUser(
    user_id=uuid4(),
    email="student@example.invalid",
    access_token="tok-stu",
    # Spoofed claim in JWT metadata must NEVER grant CR privileges
    claims={"role": "primary_cr", "user_metadata": {"role": "primary_cr"}},
)


class FakeMembershipRepo:
    def __init__(self, rows: list[ClassMembershipContext]) -> None:
        self._rows = rows

    async def list_for_user(self, user: AuthenticatedUser) -> list[ClassMembershipContext]:
        return [r for r in self._rows if r.user_id == user.user_id and r.is_active]

    async def get_for_user_in_class(
        self,
        user: AuthenticatedUser,
        class_id: UUID,
    ) -> ClassMembershipContext | None:
        for row in self._rows:
            if row.user_id == user.user_id and row.class_id == class_id and row.is_active:
                return row
        return None


def _build_test_client(current_user: AuthenticatedUser | None) -> TestClient:
    app = create_app()

    # Mount minimal guarded probe routes strictly inside test app to verify RBAC helpers
    probe = APIRouter(prefix="/api/v1/classes/{class_id}")

    @probe.get("/probe/primary-cr")
    async def primary_only(
        membership: Annotated[ClassMembershipContext, Depends(require_primary_cr)],
    ) -> dict[str, str]:
        return {"role": membership.role}

    @probe.get("/probe/take-attendance")
    async def take_attendance(
        membership: Annotated[
            ClassMembershipContext,
            Depends(require_cr_or_assistant("can_take_attendance")),
        ],
    ) -> dict[str, str]:
        return {"role": membership.role}

    @probe.get("/probe/export-reports")
    async def export_reports(
        membership: Annotated[
            ClassMembershipContext,
            Depends(require_cr_or_assistant("can_export_reports")),
        ],
    ) -> dict[str, str]:
        return {"role": membership.role}

    app.include_router(probe)

    repo = FakeMembershipRepo(
        [
            ClassMembershipContext(
                class_id=CLASS_A,
                user_id=CR_A_USER.user_id,
                role="primary_cr",
                can_take_attendance=True,
                can_export_reports=True,
                can_manage_students=True,
            ),
            ClassMembershipContext(
                class_id=CLASS_A,
                user_id=ASST_LIMITED_USER.user_id,
                role="assistant_cr",
                can_take_attendance=True,
                can_export_reports=False,
                can_manage_students=False,
            ),
            ClassMembershipContext(
                class_id=CLASS_A,
                user_id=STUDENT_USER.user_id,
                role="student",
            ),
        ]
    )

    app.dependency_overrides[get_membership_repository] = lambda: repo
    if current_user is not None:
        app.dependency_overrides[get_current_user] = lambda: current_user
    return TestClient(app)


def test_missing_authorization_header_returns_401() -> None:
    client = _build_test_client(current_user=None)
    response = client.get("/api/v1/auth/me")
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "authentication_failed"


def test_malformed_authorization_header_returns_401() -> None:
    client = _build_test_client(current_user=None)
    response = client.get("/api/v1/auth/me", headers={"Authorization": "Basic abc123"})
    assert response.status_code == 401


def test_authenticated_me_returns_only_active_memberships() -> None:
    client = _build_test_client(current_user=STUDENT_USER)
    response = client.get("/api/v1/auth/me")
    assert response.status_code == 200
    body = response.json()
    assert body["user_id"] == str(STUDENT_USER.user_id)
    assert len(body["memberships"]) == 1
    assert body["memberships"][0]["role"] == "student"


def test_cr_cannot_access_unrelated_class() -> None:
    client = _build_test_client(current_user=CR_A_USER)
    assert client.get(f"/api/v1/classes/{CLASS_A}/membership").status_code == 200
    assert client.get(f"/api/v1/classes/{CLASS_B}/membership").status_code == 403
    assert client.get(f"/api/v1/classes/{CLASS_B}/probe/primary-cr").status_code == 403


def test_student_with_spoofed_role_claim_denied_cr_actions() -> None:
    client = _build_test_client(current_user=STUDENT_USER)
    assert client.get(f"/api/v1/classes/{CLASS_A}/probe/primary-cr").status_code == 403
    assert client.get(f"/api/v1/classes/{CLASS_A}/probe/take-attendance").status_code == 403
    assert client.get(f"/api/v1/classes/{CLASS_A}/probe/export-reports").status_code == 403


def test_assistant_cr_respects_granular_permissions() -> None:
    client = _build_test_client(current_user=ASST_LIMITED_USER)
    # Allowed: explicitly granted can_take_attendance
    assert client.get(f"/api/v1/classes/{CLASS_A}/probe/take-attendance").status_code == 200
    # Denied: lacks can_export_reports and is not primary_cr
    assert client.get(f"/api/v1/classes/{CLASS_A}/probe/export-reports").status_code == 403
    assert client.get(f"/api/v1/classes/{CLASS_A}/probe/primary-cr").status_code == 403
