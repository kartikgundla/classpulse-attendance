# ClassPulse

> Mobile-first Student Attendance Management System for Class Representatives (CRs) and students in diploma and college classes.

**Current Status:** **Phase 0 & Phase 1 complete** (documentation, architecture, database schema design with ER diagram, monorepo structure, React + Vite + TypeScript + Tailwind frontend foundation, FastAPI backend foundation with `/api/v1/health`, and CI pipeline). Domain features begin in Phase 2 after approval.

## Features

### Implemented (Phase 1 Foundation)
- Modular monorepo (`frontend/`, `backend/`, `supabase/`, `docs/`, `.github/workflows/`)
- FastAPI backend foundation with strict Pydantic v2 config, CORS, security headers, request IDs, standardized errors, and `GET /api/v1/health`
- React + Vite + TypeScript + Tailwind CSS mobile-first shell with Router, TanStack Query, Supabase client bootstrap, and light/dark-aware landing view
- Ruff, Pytest, ESLint, TypeScript strict checking, and GitHub Actions CI

### Planned (Phases 2–10)
- Supabase PostgreSQL migrations, RLS policies, asymmetric JWKS auth, and RBAC (`primary_cr`, `assistant_cr`, `student`, future `faculty`)
- Multi-class setup, student CRUD & CSV/Excel import, subject CRUD, flexible practical batches
- Fast mobile-first manual attendance marking (lectures & batch-isolated practicals), atomic submission, locking, and audit logs
- Centralized weighted attendance calculation engine (`late` / `excused` configurable)
- Student dashboard, calendar, low-attendance alerts, and correction request workflow
- 9-sheet professionally formatted OpenPyXL `.xlsx` report exports
- Installable PWA, Vercel & Render deployment configs
- Optional room-area proximity verification (with documented indoor GPS limits)
- Optional institution-approved 1:1 consent-based face verification (isolated, disabled by default)
- IndexedDB offline unsent drafts with idempotency and conflict review

## Tech Stack

- **Frontend:** React, Vite, TypeScript, Tailwind CSS, Lucide React, React Router, TanStack Query, React Hook Form + Zod
- **Backend:** Python 3.12, FastAPI, Pydantic v2, Supabase Python client, OpenPyXL, Pytest, Ruff
- **Database & Auth:** Supabase PostgreSQL, Supabase Auth (publishable/secret API keys + asymmetric JWKS), Row Level Security

## Architecture Overview

```text
CR / Student → React PWA (Vercel) → FastAPI /api/v1 (Render) → Supabase PostgreSQL + Auth + RLS
```

See [docs/architecture.md](docs/architecture.md) and [docs/database.md](docs/database.md) (including the Mermaid ER diagram) for full details.

## Quick Start

### Backend
```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
uvicorn app.main:app --reload --port 8000
```

### Frontend
```bash
cd frontend
npm install
npm run dev
```

### Verification Commands
```bash
# Backend
cd backend && ruff check . && ruff format --check . && pytest

# Frontend
cd frontend && npm run lint && npm run typecheck && npm run build
```

## Documentation Index

- [Requirements](docs/requirements.md)
- [Architecture](docs/architecture.md)
- [Attendance Rules & State Machine](docs/attendance-rules.md)
- [Database Schema & ER Diagram](docs/database.md)
- [Implementation Checklist](docs/implementation-checklist.md)
- [API Contract](docs/api.md)
- [Security Design](docs/security.md)
- [Privacy & Smart Attendance Policy](docs/privacy.md)
- [Local Setup Guide](docs/setup.md)
- [Deployment Overview](docs/deployment.md)

## Security & Smart Attendance Notes

- Never commit `.env` files, `SUPABASE_SECRET_KEY`, real student records, or biometric data.
- Publishable keys (`sb_publishable_...`) are browser-safe only with RLS enabled on all tables.
- GPS room-area checks are approximate location evidence only—not infallible indoor verification.
- Face verification is disabled by default and requires explicit consent, institutional approval, and legal/privacy review before production use.
