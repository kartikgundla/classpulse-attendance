# ClassPulse — Security Design & Threat Controls

## 1. Authentication & Key Hygiene (Verified Against Supabase Docs)

- **API keys:**
  - Frontend uses `VITE_SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...`), safe in browsers only when RLS is enabled on every table.
  - Backend uses `SUPABASE_SECRET_KEY` (`sb_secret_...`), which maps to `BYPASSRLS` (`service_role`) and **must never** be exposed to the frontend, logs, or URLs.
  - Legacy `anon`/`service_role` keys are scheduled for deprecation in early 2027; ClassPulse targets the new publishable/secret key standard.
  - Publishable and secret keys are **not JWTs** and must only be sent in the `apikey` header, never as `Authorization: Bearer`.
- **JWT validation:**
  - Protected FastAPI routes validate `Authorization: Bearer <access_token>` against Supabase Auth's asymmetric JWKS endpoint (`<SUPABASE_JWT_ISSUER>/.well-known/jwks.json`), caching keys for at most 10 minutes to support key rotation and revocation.
  - Legacy HS256 projects fall back to verifying tokens via the Supabase Auth server instead of embedding a shared JWT secret in frontend or untrusted services.
  - Token issuer (`iss`), expiration (`exp`), and subject (`sub`) are strictly checked.

## 2. Authorization & Defense in Depth

1. **Class-level RBAC in FastAPI:** Every protected endpoint inspects `class_memberships` and verifies role + granular flags (`can_take_attendance`, `can_export_reports`, `can_manage_students`) before executing any privileged query. Client-supplied `class_id`, `student_id`, or role claims are never trusted without server-side membership checks.
2. **PostgreSQL Row Level Security (RLS):** Enabled on every `public` table as defense-in-depth against direct publishable-key access.
3. **Students:** Zero direct write access to `attendance_records` or `attendance_sessions`; read scope strictly limited to their own rows and finalized sessions (`submitted`/`locked`). Full-class exports are blocked for students (`403 Forbidden`).
4. **Assistant CR:** Cannot transfer ownership, change critical class settings, manage roles, or unlock locked sessions unless explicitly granted.

## 3. Application Security Controls

- **CORS:** Restricted strictly to configured `FRONTEND_ORIGIN` origins (no wildcard `*` with credentials).
- **Security headers:** `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy` scoped conservatively.
- **Input validation:** Pydantic v2 on backend, Zod on frontend, strict file-type/size/row-limit validation on CSV/Excel imports, formula-injection sanitization on exported Excel text fields where user-supplied strings begin with `=`, `+`, `-`, or `@`.
- **No sensitive logging:** Never log tokens, passwords, invitation codes, raw GPS coordinates, or biometric data.
- **Account linking:** Student invitations store only SHA-256 `token_hash` with expiration and single-use `used_at`. Plain-text PINs or open roll-number lookup are prohibited.
- **Idempotency & duplicate protection:** Server-side unique constraints and `idempotency_key` handling prevent double-counted submissions.
- **Smart attendance tamper resistance:** Frontend verification results are never trusted; the backend independently evaluates session state, eligibility, and policy rules.

## 4. Planned Security Test Matrix (Phase 2 & 4)

- Student cannot `PUT`/`POST` attendance records (`403`).
- Student cannot read another student's records or summary (`403`/`404`).
- CR of Class A cannot read/write/export Class B (`403`).
- Assistant CR cannot perform `primary_cr`-only actions (`403`).
- Unauthorized caller cannot download class Excel exports (`401`/`403`).
- Expired/missing/forged JWT rejected (`401`).
- Tampered frontend smart-attendance payload cannot bypass backend verification checks.
