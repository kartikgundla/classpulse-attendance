# ClassPulse — Deployment Overview

> Target topology (configurations will be finalized in Phase 7):
> **Frontend:** Vercel · **Backend:** Render · **Database/Auth:** Supabase

## 1. Supabase (Database & Auth)
- Provision separate staging and production projects.
- Enable asymmetric JWT signing keys (`/.well-known/jwks.json`).
- Apply version-controlled SQL migrations (`supabase db push`) via reviewed PR workflow; never run ad-hoc destructive SQL in production.
- Confirm RLS is enabled on every `public` table.

## 2. Render (FastAPI Backend)
- Root directory: `backend`
- Build command: `pip install -r requirements.txt`
- Start command: `uvicorn app.main:app --host 0.0.0.0 --port $PORT`
- Health check path: `/api/v1/health`
- Environment variables: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_JWT_ISSUER`, `FRONTEND_ORIGIN`, `ENVIRONMENT=production`, `TIMEZONE=Asia/Kolkata`.
- Keep `SUPABASE_SECRET_KEY` strictly in Render's secret env store.

## 3. Vercel (React PWA Frontend)
- Root directory: `frontend`
- Build command: `npm run build`
- Output directory: `dist`
- Configure SPA rewrite (`/* -> /index.html`) in `vercel.json` (Phase 7).
- Environment variables: `VITE_API_BASE_URL`, `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`.
- Enforce HTTPS (required for PWA installation, Geolocation API, and Camera API).

## 4. Pre-Production Checklist
- CORS `FRONTEND_ORIGIN` set strictly to the production Vercel domain.
- OpenAPI `/docs` disabled or restricted when `ENVIRONMENT=production`.
- All GitHub Actions checks (lint, typecheck, build, tests) passing on `main`.
- No secrets, real student data, or biometric data present in git history.
