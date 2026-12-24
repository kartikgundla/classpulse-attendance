from datetime import UTC, datetime
from typing import Literal

from pydantic import BaseModel


class HealthResponse(BaseModel):
    """Health check response schema."""

    status: Literal["ok"] = "ok"
    service: str
    version: str
    environment: str
    timezone: str
    timestamp: datetime
    supabase_configured: bool

    @classmethod
    def build(
        cls,
        *,
        service: str,
        version: str,
        environment: str,
        timezone: str,
        supabase_configured: bool,
    ) -> "HealthResponse":
        return cls(
            service=service,
            version=version,
            environment=environment,
            timezone=timezone,
            timestamp=datetime.now(UTC),
            supabase_configured=supabase_configured,
        )
