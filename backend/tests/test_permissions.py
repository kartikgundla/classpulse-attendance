from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.api.v1.classes import get_db
from app.core.security import AuthenticatedUser
from app.dependencies.auth import get_current_user, get_membership_repository
from app.main import app
from app.schemas.auth import ClassMembershipContext

CLASS = uuid4()
USER = AuthenticatedUser(user_id=uuid4(), access_token="test")


class Repo:
    def __init__(self, role):
        self.role = role

    async def get_for_user_in_class(self, user, class_id):
        if self.role is None or class_id != CLASS:
            return None
        return ClassMembershipContext(
            class_id=class_id, user_id=user.user_id, role=self.role, is_active=True
        )


@pytest.fixture
def call():
    db = MagicMock()

    def _call(role, method, path, **kwargs):
        app.dependency_overrides[get_current_user] = lambda: USER
        app.dependency_overrides[get_membership_repository] = lambda: Repo(role)
        app.dependency_overrides[get_db] = lambda: db
        response = TestClient(app).request(method, f"/api/v1{path}", **kwargs)
        assert not db.mock_calls, "database was touched before access was denied"
        return response.status_code

    yield _call
    app.dependency_overrides.clear()


STUDENT = {"roll_number": "1", "full_name": "Test Student"}


@pytest.mark.parametrize(
    "role,method,path,body",
    [
        ("student", "GET", f"/classes/{CLASS}/students", None),
        ("student", "POST", f"/classes/{CLASS}/students", STUDENT),
        ("student", "GET", f"/classes/{CLASS}/sessions", None),
        ("assistant_cr", "POST", f"/classes/{CLASS}/students", STUDENT),
        ("assistant_cr", "POST", f"/classes/{CLASS}/batches", {"code": "B1", "name": "B1"}),
        (None, "GET", f"/classes/{CLASS}/students", None),
        ("primary_cr", "GET", f"/classes/{uuid4()}/students", None),
    ],
)
def test_access_denied(call, role, method, path, body):
    assert call(role, method, path, json=body) == 403


def test_missing_token_is_rejected():
    assert TestClient(app).get("/api/v1/corrections").status_code == 401


def test_student_cannot_request_absent(call):
    body = {"session_id": str(uuid4()), "requested_status": "absent", "reason": "wrong mark"}
    assert call("student", "POST", "/corrections", json=body) == 422