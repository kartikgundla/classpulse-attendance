from typing import Protocol
from uuid import UUID

from app.core.config import Settings
from app.core.security import AuthenticatedUser
from app.core.supabase import create_user_scoped_client
from app.schemas.auth import ClassMembershipContext


class MembershipRepository(Protocol):
    """Abstract repository interface for reading authoritative class memberships."""

    async def list_for_user(self, user: AuthenticatedUser) -> list[ClassMembershipContext]: ...

    async def get_for_user_in_class(
        self,
        user: AuthenticatedUser,
        class_id: UUID,
    ) -> ClassMembershipContext | None: ...


class SupabaseMembershipRepository:
    """Reads class memberships through an RLS-enforced user-scoped Supabase client."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings

    async def list_for_user(self, user: AuthenticatedUser) -> list[ClassMembershipContext]:
        client = create_user_scoped_client(self._settings, user.access_token)
        response = (
            client.table("class_memberships")
            .select(
                "class_id,user_id,role,can_take_attendance,"
                "can_export_reports,can_manage_students,is_active"
            )
            .eq("user_id", str(user.user_id))
            .eq("is_active", True)
            .execute()
        )
        rows = response.data or []
        return [ClassMembershipContext.model_validate(row) for row in rows]

    async def get_for_user_in_class(
        self,
        user: AuthenticatedUser,
        class_id: UUID,
    ) -> ClassMembershipContext | None:
        client = create_user_scoped_client(self._settings, user.access_token)
        response = (
            client.table("class_memberships")
            .select(
                "class_id,user_id,role,can_take_attendance,"
                "can_export_reports,can_manage_students,is_active"
            )
            .eq("class_id", str(class_id))
            .eq("user_id", str(user.user_id))
            .eq("is_active", True)
            .limit(1)
            .execute()
        )
        rows = response.data or []
        if not rows:
            return None
        return ClassMembershipContext.model_validate(rows[0])
