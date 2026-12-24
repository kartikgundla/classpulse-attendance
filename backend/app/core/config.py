from functools import lru_cache
from typing import Literal

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings loaded from environment variables."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    app_name: str = "ClassPulse API"
    app_version: str = "0.1.0"
    api_v1_prefix: str = "/api/v1"
    environment: Literal["development", "staging", "production", "test"] = "development"
    timezone: str = "Asia/Kolkata"

    # Comma-separated allowed frontend origins (no wildcard credentials in production)
    frontend_origin: str = "http://localhost:5173"

    # Supabase configuration (use publishable/secret keys; never expose secret key to frontend)
    supabase_url: str = ""
    supabase_publishable_key: str = ""
    supabase_secret_key: str = ""
    supabase_jwt_issuer: str = ""

    # JWT verification settings (max 10 min JWKS cache per Supabase signing-key docs)
    jwt_audience: str = "authenticated"
    jwks_cache_ttl_seconds: int = 600

    @property
    def cors_origins(self) -> list[str]:
        return [origin.strip() for origin in self.frontend_origin.split(",") if origin.strip()]

    @field_validator("timezone")
    @classmethod
    def validate_timezone_not_empty(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("TIMEZONE must not be empty.")
        return cleaned

    @field_validator("jwks_cache_ttl_seconds")
    @classmethod
    def validate_jwks_ttl(cls, value: int) -> int:
        if value <= 0 or value > 600:
            raise ValueError("JWKS cache TTL must be between 1 and 600 seconds.")
        return value

    @property
    def is_production(self) -> bool:
        return self.environment == "production"

    @property
    def supabase_configured(self) -> bool:
        return bool(self.supabase_url and self.supabase_publishable_key)

    @property
    def resolved_jwt_issuer(self) -> str:
        if self.supabase_jwt_issuer.strip():
            return self.supabase_jwt_issuer.strip().rstrip("/")
        if self.supabase_url.strip():
            return f"{self.supabase_url.strip().rstrip('/')}/auth/v1"
        return ""

    @property
    def supabase_jwks_url(self) -> str:
        issuer = self.resolved_jwt_issuer
        return f"{issuer}/.well-known/jwks.json" if issuer else ""


@lru_cache
def get_settings() -> Settings:
    """Return cached settings instance."""
    return Settings()
