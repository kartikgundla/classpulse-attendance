# ClassPulse — Local Setup Guide

## Prerequisites

- **Node.js** 22+ and **npm** 10+
- **Python** 3.12+
- **Ruff** (installed via `backend/requirements-dev.txt` or globally)
- **Supabase** project (cloud or local Supabase CLI) — required starting Phase 2

## 1. Environment Configuration

Copy the example environment files and populate your own values (never commit real `.env` files):

```bash
cp .env.example .env
cp frontend/.env.example frontend/.env.local
cp backend/.env.example backend/.env
```

See `.env.example` for the exact variable names (`VITE_SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWT_ISSUER`, etc.).

## 2. Backend Setup (FastAPI)

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt

# Run API server
uvicorn app.main:app --reload --port 8000

# Lint, format check, and tests
ruff check .
ruff format --check .
pytest
```

Health check: `curl http://localhost:8000/api/v1/health`

## 3. Frontend Setup (React + Vite + TypeScript)

```bash
cd frontend
npm install

# Run dev server
npm run dev

# Lint, type check, and production build
npm run lint
npm run typecheck
npm run build
```

## 4. Supabase Setup (Phase 2+)

1. Create a Supabase project and enable **JWT Signing Keys** (asymmetric RSA/ECC recommended).
2. In **Project Settings → API Keys**, copy:
   - Project URL (`https://<project_ref>.supabase.co`)
   - Publishable key (`sb_publishable_...`) → frontend & backend
   - Secret key (`sb_secret_...`) → **backend only**
3. Set `SUPABASE_JWT_ISSUER=https://<project_ref>.supabase.co/auth/v1`.
4. Migrations under `supabase/migrations/` will be applied via `supabase db push` once authored in Phase 2.
