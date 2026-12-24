from supabase import Client, ClientOptions, create_client

from app.core.config import Settings
from app.core.exceptions import ConfigurationError


def create_user_scoped_client(settings: Settings, access_token: str) -> Client:
    """Create a Supabase client scoped to the caller's JWT (RLS enforced).

    Uses the publishable key (sb_publishable_...) in ``apikey`` and the caller's
    access token in ``Authorization: Bearer``. Never passes API keys as Bearer JWTs.
    """
    if not settings.supabase_configured:
        raise ConfigurationError("Supabase URL and publishable key are not configured.")

    options = ClientOptions(headers={"Authorization": f"Bearer {access_token}"})
    return create_client(settings.supabase_url, settings.supabase_publishable_key, options=options)


def create_admin_client(settings: Settings) -> Client:
    """Create a privileged server-only Supabase client using SUPABASE_SECRET_KEY.

    WARNING: Secret keys bypass PostgreSQL Row Level Security (BYPASSRLS).
    Callers MUST enforce authentication, class membership, role, and resource ownership
    checks in FastAPI BEFORE invoking any query on this client.
    """
    if not settings.supabase_url or not settings.supabase_secret_key:
        raise ConfigurationError("Supabase secret key is not configured on the server.")

    return create_client(settings.supabase_url, settings.supabase_secret_key)
