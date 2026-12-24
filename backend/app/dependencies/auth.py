from collections.abc import Callable, Coroutine
from typing import Annotated, Any
from uuid import UUID

from fastapi import Depends, Header, Path

from app.core.config import Settings, get_settings
from app.core.exceptions import AuthenticationError, AuthorizationError
from app.core.security import AuthenticatedUser, SupabaseJWTVerifier, get_jwt_verifier
from app.repositories.membership_repo import MembershipRepository, SupabaseMembershipRepository
from app.schemas.auth import ClassMembershipContext, ClassPermission, ClassRole


def _extract_bearer_token(authorization: str | None) -> str:
    if not authorization:
        raise AuthenticationError("Missing Authorization header.")
    parts = authorization.split()
    if len(parts) != 2 or parts[0].lower() != "bearer" or not parts[1]:
        raise AuthenticationError("Authorization header must use Bearer token format.")
    return parts[1]


async def get_current_user(
    verifier: Annotated[SupabaseJWTVerifier, Depends(get_jwt_verifier)],
    authorization: Annotated[str | None, Header()] = None,
) -> AuthenticatedUser:
    """Validate Bearer JWT and return the authenticated caller identity."""
    token = _extract_bearer_token(authorization)
    return await verifier.verify(token)


def get_membership_repository(
    settings: Annotated[Settings, Depends(get_settings)],
) -> MembershipRepository:
    """Return membership repository dependency (overridable in tests)."""
    return SupabaseMembershipRepository(settings)


async def require_class_member(
    class_id: Annotated[UUID, Path(description="Target class UUID")],
    user: Annotated[AuthenticatedUser, Depends(get_current_user)],
    repo: Annotated[MembershipRepository, Depends(get_membership_repository)],
) -> ClassMembershipContext:
    """Verify the authenticated user holds an active membership in ``class_id``.

    Never trusts client-supplied role claims in JWT metadata or request bodies.
    """
    membership = await repo.get_for_user_in_class(user, class_id)
    if membership is None or not membership.is_active:
        raise AuthorizationError("You do not have access to this class.")
    return membership


def require_class_roles(
    *allowed_roles: ClassRole,
    required_permission: ClassPermission | None = None,
) -> Callable[..., Coroutine[Any, Any, ClassMembershipContext]]:
    """Build a FastAPI dependency enforcing class role and optional granular permission."""

    async def _dependency(
        membership: Annotated[ClassMembershipContext, Depends(require_class_member)],
    ) -> ClassMembershipContext:
        if membership.role not in allowed_roles:
            raise AuthorizationError("Your role is not authorized for this action.")
        if required_permission is not None and not membership.has_permission(required_permission):
            raise AuthorizationError("You lack the required class permission for this action.")
        return membership

    return _dependency


require_primary_cr = require_class_roles("primary_cr")


def require_cr_or_assistant(
    permission: ClassPermission | None = None,
) -> Callable[..., Coroutine[Any, Any, ClassMembershipContext]]:
    """Require Primary CR or Assistant CR (with optional delegated permission flag)."""
    return require_class_roles("primary_cr", "assistant_cr", required_permission=permission)
