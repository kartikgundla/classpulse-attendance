from typing import Literal
from uuid import UUID

from pydantic import BaseModel

ClassRole = Literal["primary_cr", "assistant_cr", "student", "faculty"]
ClassPermission = Literal["can_take_attendance", "can_export_reports", "can_manage_students"]


class ClassMembershipContext(BaseModel):
    """Authoritative class membership and permission flags resolved from PostgreSQL."""

    class_id: UUID
    user_id: UUID
    role: ClassRole
    can_take_attendance: bool = False
    can_export_reports: bool = False
    can_manage_students: bool = False
    is_active: bool = True

    def has_permission(self, permission: ClassPermission) -> bool:
        """Primary CR holds all permissions; Assistant CR holds explicit flags only."""
        if not self.is_active:
            return False
        if self.role == "primary_cr":
            return True
        if self.role == "assistant_cr":
            return bool(getattr(self, permission, False))
        return False


class MeResponse(BaseModel):
    """Authenticated user identity and active class memberships."""

    user_id: UUID
    email: str | None = None
    memberships: list[ClassMembershipContext]
