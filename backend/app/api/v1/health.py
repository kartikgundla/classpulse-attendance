from typing import Annotated

from fastapi import APIRouter, Depends

from app.core.config import Settings, get_settings
from app.schemas.health import HealthResponse

router = APIRouter(tags=["system"])


@router.get("/health", response_model=HealthResponse, summary="Service health check")
async def health_check(settings: Annotated[Settings, Depends(get_settings)]) -> HealthResponse:
    """Return basic service readiness without exposing secrets or internals."""
    return HealthResponse.build(
        service=settings.app_name,
        version=settings.app_version,
        environment=settings.environment,
        timezone=settings.timezone,
        supabase_configured=settings.supabase_configured,
    )
