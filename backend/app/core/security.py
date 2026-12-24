import asyncio
import time
from typing import Any
from uuid import UUID

import httpx
import jwt
from jwt import PyJWK
from pydantic import BaseModel, Field

from app.core.config import Settings, get_settings
from app.core.exceptions import AuthenticationError, ConfigurationError

ALLOWED_ASYMMETRIC_ALGS = ("ES256", "RS256", "EdDSA")


class AuthenticatedUser(BaseModel):
    """Verified caller identity derived strictly from a validated Supabase JWT."""

    user_id: UUID
    email: str | None = None
    access_token: str = Field(repr=False)
    claims: dict[str, Any] = Field(default_factory=dict, repr=False)


class SupabaseJWTVerifier:
    """Verify Supabase Auth access tokens via asymmetric JWKS with Auth-server fallback.

    Security notes:
    - Caches public JWKS keys for at most ``jwks_cache_ttl_seconds`` (<= 600s).
    - Performs at most one forced JWKS refresh on unknown ``kid`` to support key rotation.
    - Rejects ``alg: none`` and refuses to verify HS256 locally with a shared secret.
      For legacy HS256 tokens, verifies directly against Supabase Auth ``/user`` using
      the publishable key in the ``apikey`` header (never as Bearer JWT).
    """

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._jwks_cache: dict[str, PyJWK] = {}
        self._jwks_fetched_at: float = 0.0
        self._lock = asyncio.Lock()

    async def verify(self, token: str) -> AuthenticatedUser:
        if not token or token.count(".") != 2:
            raise AuthenticationError("Malformed access token.")

        if not self._settings.supabase_configured and not self._settings.resolved_jwt_issuer:
            raise ConfigurationError("Authentication service is not configured.")

        try:
            header = jwt.get_unverified_header(token)
        except jwt.InvalidTokenError as exc:
            raise AuthenticationError("Invalid access token header.") from exc

        alg = header.get("alg")
        if not isinstance(alg, str) or alg.lower() == "none":
            raise AuthenticationError("Unsupported token signing algorithm.")

        if alg in ALLOWED_ASYMMETRIC_ALGS:
            return await self._verify_asymmetric(token, alg=alg, kid=header.get("kid"))

        if alg == "HS256":
            return await self._verify_via_auth_server(token)

        raise AuthenticationError(f"Unsupported token signing algorithm: {alg}")

    async def _verify_asymmetric(
        self,
        token: str,
        *,
        alg: str,
        kid: str | None,
    ) -> AuthenticatedUser:
        jwk = await self._get_signing_key(kid)
        if jwk is None:
            raise AuthenticationError("Signing key not found for access token.")

        issuer = self._settings.resolved_jwt_issuer
        try:
            claims = jwt.decode(
                token,
                jwk.key,
                algorithms=[alg],
                audience=self._settings.jwt_audience,
                issuer=issuer,
                options={"require": ["exp", "sub", "iss"]},
            )
        except jwt.ExpiredSignatureError as exc:
            raise AuthenticationError("Access token has expired.") from exc
        except jwt.InvalidTokenError as exc:
            raise AuthenticationError("Invalid access token.") from exc

        return self._claims_to_user(claims, token)

    async def _verify_via_auth_server(self, token: str) -> AuthenticatedUser:
        if not self._settings.supabase_configured:
            raise ConfigurationError(
                "Supabase URL and publishable key are required to verify HS256 tokens."
            )

        url = f"{self._settings.supabase_url.rstrip('/')}/auth/v1/user"
        headers = {
            "apikey": self._settings.supabase_publishable_key,
            "Authorization": f"Bearer {token}",
        }
        response = await self._get(url, headers=headers)
        if response.status_code != 200:
            raise AuthenticationError("Access token rejected by authentication server.")

        data = response.json()
        raw_sub = data.get("id")
        if not raw_sub:
            raise AuthenticationError("Authentication response missing user identifier.")

        try:
            user_id = UUID(str(raw_sub))
        except ValueError as exc:
            raise AuthenticationError("Invalid user identifier in token.") from exc

        return AuthenticatedUser(
            user_id=user_id,
            email=data.get("email"),
            access_token=token,
            claims={"sub": str(user_id), "email": data.get("email")},
        )

    async def _get_signing_key(self, kid: str | None) -> PyJWK | None:
        now = time.monotonic()
        cache_fresh = (
            bool(self._jwks_cache)
            and (now - self._jwks_fetched_at) < self._settings.jwks_cache_ttl_seconds
        )
        if cache_fresh and kid and kid in self._jwks_cache:
            return self._jwks_cache[kid]
        if cache_fresh and kid is None and len(self._jwks_cache) == 1:
            return next(iter(self._jwks_cache.values()))

        async with self._lock:
            now = time.monotonic()
            cache_fresh = (
                bool(self._jwks_cache)
                and (now - self._jwks_fetched_at) < self._settings.jwks_cache_ttl_seconds
            )
            if cache_fresh and kid and kid in self._jwks_cache:
                return self._jwks_cache[kid]
            await self._refresh_jwks()

        if kid:
            return self._jwks_cache.get(kid)
        if len(self._jwks_cache) == 1:
            return next(iter(self._jwks_cache.values()))
        return None

    async def _refresh_jwks(self) -> None:
        jwks_url = self._settings.supabase_jwks_url
        if not jwks_url:
            raise ConfigurationError("SUPABASE_JWT_ISSUER or SUPABASE_URL must be set.")

        response = await self._get(jwks_url)
        if response.status_code != 200:
            raise AuthenticationError("Unable to retrieve signing keys for token verification.")

        payload = response.json()
        raw_keys = payload.get("keys", [])
        parsed: dict[str, PyJWK] = {}
        for item in raw_keys:
            key_id = item.get("kid")
            if isinstance(key_id, str) and key_id:
                parsed[key_id] = PyJWK.from_dict(item)

        self._jwks_cache = parsed
        self._jwks_fetched_at = time.monotonic()

    async def _get(self, url: str, headers: dict[str, str] | None = None) -> httpx.Response:
        if self._http_client is not None:
            return await self._http_client.get(url, headers=headers, timeout=5.0)
        async with httpx.AsyncClient() as client:
            return await client.get(url, headers=headers, timeout=5.0)

    @staticmethod
    def _claims_to_user(claims: dict[str, Any], token: str) -> AuthenticatedUser:
        raw_sub = claims.get("sub")
        if not isinstance(raw_sub, str):
            raise AuthenticationError("Access token missing subject claim.")
        try:
            user_id = UUID(raw_sub)
        except ValueError as exc:
            raise AuthenticationError("Invalid subject UUID in access token.") from exc

        email = claims.get("email")
        return AuthenticatedUser(
            user_id=user_id,
            email=email if isinstance(email, str) else None,
            access_token=token,
            claims=claims,
        )


_default_verifier: SupabaseJWTVerifier | None = None


def get_jwt_verifier() -> SupabaseJWTVerifier:
    """Return shared JWT verifier dependency (overridable in tests)."""
    global _default_verifier
    if _default_verifier is None:
        _default_verifier = SupabaseJWTVerifier(get_settings())
    return _default_verifier
