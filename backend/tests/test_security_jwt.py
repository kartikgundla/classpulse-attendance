import json
import time
from uuid import uuid4

import httpx
import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import ec
from jwt.algorithms import ECAlgorithm

from app.core.config import Settings
from app.core.exceptions import AuthenticationError
from app.core.security import SupabaseJWTVerifier

ISSUER = "https://example.supabase.co/auth/v1"
SUPABASE_URL = "https://example.supabase.co"
PUBLISHABLE_KEY = "sb_publishable_test_key"


def _make_ec_key_and_jwk(kid: str) -> tuple[ec.EllipticCurvePrivateKey, dict[str, object]]:
    private_key = ec.generate_private_key(ec.SECP256R1())
    jwk_dict = json.loads(ECAlgorithm.to_jwk(private_key.public_key()))
    jwk_dict["kid"] = kid
    jwk_dict["alg"] = "ES256"
    jwk_dict["use"] = "sig"
    return private_key, jwk_dict


def _make_settings() -> Settings:
    return Settings(
        supabase_url=SUPABASE_URL,
        supabase_publishable_key=PUBLISHABLE_KEY,
        supabase_jwt_issuer=ISSUER,
        jwt_audience="authenticated",
        jwks_cache_ttl_seconds=600,
    )


def _sign_es256(
    private_key: ec.EllipticCurvePrivateKey,
    kid: str,
    *,
    sub: str | None = None,
    iss: str = ISSUER,
    aud: str = "authenticated",
    exp_offset: int = 3600,
    email: str = "student@example.invalid",
) -> str:
    payload = {
        "sub": sub or str(uuid4()),
        "iss": iss,
        "aud": aud,
        "exp": int(time.time()) + exp_offset,
        "email": email,
    }
    return jwt.encode(payload, private_key, algorithm="ES256", headers={"kid": kid})


@pytest.mark.asyncio
async def test_valid_asymmetric_es256_jwt_verified_via_jwks() -> None:
    priv, pub_jwk = _make_ec_key_and_jwk("key-1")
    user_id = str(uuid4())
    token = _sign_es256(priv, "key-1", sub=user_id, email="cr@example.invalid")

    def handler(request: httpx.Request) -> httpx.Response:
        assert str(request.url) == f"{ISSUER}/.well-known/jwks.json"
        return httpx.Response(200, json={"keys": [pub_jwk]})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        verifier = SupabaseJWTVerifier(_make_settings(), http_client=client)
        user = await verifier.verify(token)

    assert str(user.user_id) == user_id
    assert user.email == "cr@example.invalid"


@pytest.mark.asyncio
async def test_expired_jwt_is_rejected() -> None:
    priv, pub_jwk = _make_ec_key_and_jwk("key-1")
    token = _sign_es256(priv, "key-1", exp_offset=-60)

    transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"keys": [pub_jwk]}))
    async with httpx.AsyncClient(transport=transport) as client:
        verifier = SupabaseJWTVerifier(_make_settings(), http_client=client)
        with pytest.raises(AuthenticationError, match="expired"):
            await verifier.verify(token)


@pytest.mark.asyncio
async def test_wrong_issuer_and_audience_rejected() -> None:
    priv, pub_jwk = _make_ec_key_and_jwk("key-1")
    bad_issuer_token = _sign_es256(priv, "key-1", iss="https://evil.example.com/auth/v1")
    bad_aud_token = _sign_es256(priv, "key-1", aud="wrong-audience")

    transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"keys": [pub_jwk]}))
    async with httpx.AsyncClient(transport=transport) as client:
        verifier = SupabaseJWTVerifier(_make_settings(), http_client=client)
        with pytest.raises(AuthenticationError):
            await verifier.verify(bad_issuer_token)
        with pytest.raises(AuthenticationError):
            await verifier.verify(bad_aud_token)


@pytest.mark.asyncio
async def test_forged_signature_and_alg_none_rejected() -> None:
    _, pub_jwk = _make_ec_key_and_jwk("key-1")
    attacker_priv, _ = _make_ec_key_and_jwk("key-1")
    forged = _sign_es256(attacker_priv, "key-1")
    alg_none = jwt.encode(
        {"sub": str(uuid4()), "iss": ISSUER, "aud": "authenticated", "exp": int(time.time()) + 300},
        key="",
        algorithm="none",
    )

    transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"keys": [pub_jwk]}))
    async with httpx.AsyncClient(transport=transport) as client:
        verifier = SupabaseJWTVerifier(_make_settings(), http_client=client)
        with pytest.raises(AuthenticationError):
            await verifier.verify(forged)
        with pytest.raises(AuthenticationError, match="Unsupported"):
            await verifier.verify(alg_none)


@pytest.mark.asyncio
async def test_jwks_refreshes_once_on_key_rotation() -> None:
    priv_1, jwk_1 = _make_ec_key_and_jwk("key-1")
    priv_2, jwk_2 = _make_ec_key_and_jwk("key-2")
    calls = 0

    def handler(_: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        keys = [jwk_1] if calls == 1 else [jwk_1, jwk_2]
        return httpx.Response(200, json={"keys": keys})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        verifier = SupabaseJWTVerifier(_make_settings(), http_client=client)
        await verifier.verify(_sign_es256(priv_1, "key-1"))
        # Same kid hits cache without second HTTP call
        await verifier.verify(_sign_es256(priv_1, "key-1"))
        assert calls == 1
        # Rotated kid triggers refresh
        await verifier.verify(_sign_es256(priv_2, "key-2"))
        assert calls == 2


@pytest.mark.asyncio
async def test_hs256_token_falls_back_to_auth_server_with_apikey_header() -> None:
    user_id = str(uuid4())
    hs_token = jwt.encode(
        {"sub": user_id, "exp": int(time.time()) + 300},
        "legacy-hs256-secret-only-used-in-unit-tests-32b",
        algorithm="HS256",
    )

    def handler(request: httpx.Request) -> httpx.Response:
        assert str(request.url) == f"{SUPABASE_URL}/auth/v1/user"
        assert request.headers["apikey"] == PUBLISHABLE_KEY
        assert request.headers["authorization"] == f"Bearer {hs_token}"
        return httpx.Response(200, json={"id": user_id, "email": "legacy@example.invalid"})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        verifier = SupabaseJWTVerifier(_make_settings(), http_client=client)
        user = await verifier.verify(hs_token)

    assert str(user.user_id) == user_id
    assert user.email == "legacy@example.invalid"
