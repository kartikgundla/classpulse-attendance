from typing import Annotated

from fastapi import APIRouter, Depends

from app.core.security import AuthenticatedUser
from app.dependencies.auth import (
    get_current_user,
    get_membership_repository,
    require_class_member,
)
from app.repositories.membership_repo import MembershipRepository
from app.schemas.auth import ClassMembershipContext, MeResponse

router = APIRouter(tags=["auth"])


@router.get("/auth/me", response_model=MeResponse, summary="Get authenticated user and memberships")
async def get_me(
    user: Annotated[AuthenticatedUser, Depends(get_current_user)],
    repo: Annotated[MembershipRepository, Depends(get_membership_repository)],
) -> MeResponse:
    """Return the verified caller profile ID, email, and active class memberships."""
    memberships = await repo.list_for_user(user)
    return MeResponse(user_id=user.user_id, email=user.email, memberships=memberships)


@router.get(
    "/classes/{class_id}/membership",
    response_model=ClassMembershipContext,
    summary="Get caller membership inside a class",
)
async def get_my_class_membership(
    membership: Annotated[ClassMembershipContext, Depends(require_class_member)],
) -> ClassMembershipContext:
    """Return authoritative role and permission flags for the caller inside ``class_id``."""
    return membership
