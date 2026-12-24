# ClassPulse — System Architecture

> Current status: **Phase 1 Foundation** is scaffolded. Domain modules (auth, classes, attendance engine, student portal, Excel exports, smart attendance) are documented here as the target architecture and will be implemented phase by phase.

## 1. High-Level Architecture

```mermaid
flowchart TB
    subgraph Clients["Clients (Mobile-First & Desktop)"]
        CR["CR / Assistant CR\nReact TypeScript PWA"]
        ST["Student\nReact TypeScript PWA"]
    end

    subgraph Hosting["Deployment Topology"]
        FE["Vercel\n(Static PWA + Assets)"]
        BE["Render\n(FastAPI Service)"]
        DB["Supabase\n(PostgreSQL + Auth + RLS)"]
    end

    CR -->|HTTPS| FE
    ST -->|HTTPS| FE
    CR -->|1. Sign in / Refresh Token| DB
    ST -->|1. Sign in / Refresh Token| DB
    CR -->|2. Bearer JWT + /api/v1/*| BE
    ST -->|2. Bearer JWT + /api/v1/*| BE
    BE -->|3. Verify JWT via JWKS / Auth API| DB
    BE -->|4. Parameterized Queries & RPCs| DB
```

## 2. Trust Boundaries & Authorization Flow

1. **Frontend (`frontend/`):**
   - Uses **only** `VITE_SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...`) for Supabase Auth sessions.
   - Never contains `SUPABASE_SECRET_KEY` (`sb_secret_...`) or database passwords.
   - Routes all domain reads/writes through a centralized typed API client (`src/api/`) targeting FastAPI `/api/v1`.
2. **Backend (`backend/`):**
   - FastAPI verifies the caller's `Authorization: Bearer <access_token>` JWT on every protected route using Supabase Auth's asymmetric JWKS endpoint (`<SUPABASE_JWT_ISSUER>/.well-known/jwks.json`, cached <= 10 minutes) or Auth server verification for legacy HS256 projects.
   - **Critical rule:** If FastAPI uses `SUPABASE_SECRET_KEY` (which bypasses RLS), every endpoint **must** explicitly verify class membership, role, permission flag, and resource ownership (e.g., student owns record, session belongs to class) *before* executing privileged queries. Even better, prefer user-scoped JWT requests where RLS is applicable and use server-side secret key operations strictly inside validated service layers or `SECURITY DEFINER` RPCs with explicit checks.
3. **Database (`supabase/`):**
   - Row Level Security (RLS) enabled on **every** public table as defense-in-depth.
   - Atomic multi-row writes (attendance submission, correction approval + audit log) execute inside PostgreSQL transactions/RPC functions.

## 3. Repository Layout

```text
classpulse/
├── frontend/               # React 19 + Vite + TypeScript + Tailwind CSS v4 PWA
│   ├── public/
│   └── src/
│       ├── api/            # Typed HTTP client & endpoint modules
│       ├── assets/
│       ├── components/     # Shared UI primitives (AppShell, StatCard, etc.)
│       ├── features/       # Domain feature modules (attendance, classes, students...)
│       ├── hooks/
│       ├── layouts/
│       ├── pages/
│       ├── routes/
│       ├── schemas/        # Zod validation schemas
│       ├── types/
│       └── utils/
├── backend/                # FastAPI + Pydantic v2 + OpenPyXL + Supabase Python
│   ├── app/
│   │   ├── api/v1/         # Versioned routers
│   │   ├── core/           # Config, logging, security, exceptions
│   │   ├── dependencies/   # Auth & RBAC FastAPI dependencies
│   │   ├── repositories/   # Database access adapters
│   │   ├── schemas/        # Request/response Pydantic models
│   │   ├── services/
│   │   │   ├── attendance/ # Centralized calculation & session rules
│   │   │   ├── reports/    # OpenPyXL workbook generator
│   │   │   └── verification/ # Isolated smart location & biometric interfaces
│   │   ├── utils/
│   │   └── main.py
│   └── tests/
├── supabase/               # Version-controlled SQL migrations, RLS tests, fictional seed
│   ├── migrations/
│   ├── tests/
│   └── seed.example.sql
├── docs/                   # Requirements, architecture, DB, rules, API, security, privacy
├── .github/workflows/      # CI checks (lint, typecheck, build, pytest)
├── .env.example
├── .gitignore
└── README.md
```

## 4. Key Architectural Decisions

| Decision | Choice | Rationale |
| --- | --- | --- |
| Monorepo layout | `frontend/`, `backend/`, `supabase/`, `docs/` | Clear separation of deployable units (Vercel, Render, Supabase) while keeping shared documentation and CI in one repository. |
| API versioning | `/api/v1` | Safe future evolution without breaking installed PWAs. |
| Server state | TanStack Query | Caching, invalidation, loading/error states, and easy retry/offline integration on mobile networks. |
| Forms & validation | React Hook Form + Zod (FE) and Pydantic v2 (BE) | Shared contract semantics with strict server-side enforcement. |
| Supabase keys | `sb_publishable_...` / `sb_secret_...` | Aligns with Supabase's current API key standard (legacy `anon` / `service_role` keys are scheduled for deprecation in early 2027). Sent via `apikey` header, never as Bearer JWT. |
| JWT verification | Asymmetric JWKS (`/.well-known/jwks.json`) | Fast local verification, zero-downtime key rotation, no shared secret exposed to backend workers. |
| Attendance calculations | Single centralized module (`backend/app/services/attendance/`) | Eliminates drift between CR dashboard, student dashboard, and Excel reports. |
| Biometric & geolocation isolation | Separate module (`backend/app/services/verification/`) + feature flags | Can remain completely disabled without affecting manual attendance. |
| No premature infra | No Redis, Kubernetes, or microservices | Simple 3-tier architecture easily handles hundreds of classes at ~120 students each. |

## 5. Offline Strategy (Phase 10)

- Online-first for Version 1 to guarantee data integrity.
- Phase 10 adds IndexedDB draft storage strictly for **unsent attendance drafts** (never tokens, passwords, or biometric data) with client-generated `idempotency_key` UUIDs, explicit offline badges, and transparent conflict review when a server session version has changed since the draft was loaded.
