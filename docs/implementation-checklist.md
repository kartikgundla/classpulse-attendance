# ClassPulse — Phase-Wise Implementation Checklist

## Phase 0: Repository Inspection & Planning — [Completed]
- [x] Inspect workspace and available toolchain (Node 22, npm 12, Python 3.12, Ruff 0.17).
- [x] Verify current Supabase API key naming (`sb_publishable_...` / `sb_secret_...`) and asymmetric JWKS JWT verification.
- [x] Author `docs/requirements.md`, `docs/architecture.md`, `docs/attendance-rules.md`, `docs/database.md` (with Mermaid ER diagram).
- [x] Document security, privacy, API plan, setup, and deployment notes.
- [x] Define implementation roadmap and assumptions.

## Phase 1: Project Foundation — [Completed]
- [x] Initialize modular monorepo (`frontend/`, `backend/`, `supabase/`, `docs/`, `.github/workflows/`).
- [x] Initialize Git repository on `develop` branch with strict `.gitignore` and `.env.example`.
- [x] Scaffold React + Vite + TypeScript + Tailwind CSS v4 frontend foundation with Router, TanStack Query, Supabase client setup, Lucide icons, and mobile-first responsive shell.
- [x] Scaffold FastAPI + Pydantic v2 backend foundation with settings validation, CORS, security headers, global error handling, and `GET /api/v1/health`.
- [x] Configure ESLint, TypeScript strict mode, Ruff, and Pytest.
- [x] Add GitHub Actions CI workflow (`.github/workflows/ci.yml`).
- [x] Run initial frontend lint/typecheck/build and backend ruff/pytest checks.

## Phase 2: Database & Authentication — [In Progress: Supabase & Backend Complete]
- [x] Write reproducible SQL migrations in `supabase/migrations/` (tables, constraints, indexes, triggers, RPCs).
- [x] Implement RLS policies and helper functions on every table.
- [x] Add `supabase/seed.example.sql` (fictional students only) and transactional SQL RLS tests (`supabase/tests/001_rls_isolation_test.sql`).
- [x] Implement FastAPI JWT verification service (asymmetric JWKS + HS256 Auth-server fallback).
- [x] Implement RBAC dependencies (`primary_cr`, `assistant_cr`, `student`, future `faculty`) and `/api/v1/auth/me` + `/api/v1/classes/{class_id}/membership`.
- [x] Add authentication & authorization security tests (`test_security_jwt.py`, `test_rbac.py`).
- [ ] Apply migrations & run SQL RLS tests against a live Supabase project (requires project credentials/CLI).
- [ ] Build Auth pages in frontend (Login, Register / Invite acceptance, Forgot Password).

## Phase 3: Class Management — [Pending]
- [ ] Class CRUD and class settings (threshold, timezone, attendance policy).
- [ ] Student CRUD, search/filter/sort, deactivation (preserve history).
- [ ] CSV/Excel student import with preview, duplicate validation, and downloadable template.
- [ ] One-time token student invitation & account linking flow.
- [ ] Subject CRUD (lectures, practicals, optional threshold overrides, archive).
- [ ] Practical batch CRUD and flexible student-batch membership (class-wide or subject-scoped).
- [ ] Assistant CR membership and granular permission management.

## Phase 4: Attendance Engine (Core Vertical Slice) — [Pending]
- [ ] Session CRUD with duplicate protection and validated status transitions.
- [ ] Eligible student resolver (lecture full-class vs practical batch-only).
- [ ] Atomic draft save, submission, edit, lock, reopen, cancel via database transaction/RPC.
- [ ] Mobile-first fast Take Attendance page (mark all present, roll-number search, quick toggles, live counts, undo, confirm dialog).
- [ ] Centralized calculation engine (`backend/app/services/attendance/`).
- [ ] Session history & detail views with audit log recording.
- [ ] Comprehensive unit tests for all calculation rules and edge cases.

## Phase 5: Student Dashboard & Correction Requests — [Pending]
- [ ] Student dashboard (today's attendance, semester/monthly/subject/lecture/practical breakdown, alerts, last-updated).
- [ ] Calendar & daily attendance history.
- [ ] Correction request submission, status tracking, and CR review workflow (atomic approval + audit log).
- [ ] Security tests verifying zero cross-student data leakage.

## Phase 6: Excel Report Generation — [Pending]
- [ ] OpenPyXL 9-sheet workbook generator (Class Summary, Lecture, Practical, Subject, Batch, Student-wise, Monthly, Defaulters, Session Register).
- [ ] Filterable export endpoints (class, student, subject, batch, lecture/practical, month, date range, semester, defaulters).
- [ ] Professional formatting (headers, frozen panes, filters, borders, conditional formatting, print layout).
- [ ] Automated tests validating generated `.xlsx` sheets, columns, abbreviations, and numbers.

## Phase 7: PWA & Deployment Readiness — [Pending]
- [ ] Web app manifest, icons, service worker (`vite-plugin-pwa`), install prompt.
- [ ] Responsive mobile/Android verification & dark/light theme check.
- [ ] `vercel.json`, `render.yaml` (or deployment specs), production env checklist.

## Phase 8: Optional Room-Area Control — [Pending]
- [ ] Classroom CRUD & session room association.
- [ ] Transparent optional geolocation check with explicit permission & configurable tolerance.
- [ ] Verification event logging (no raw coordinates retained), manual review fallback.
- [ ] Documented indoor GPS limitations & future Wi-Fi/beacon interface notes.

## Phase 9: Optional Consent-Based Face Verification — [Pending]
- [ ] Feature flag (`face_verification_enabled`), informed consent UI, withdrawal & deletion requests.
- [ ] Isolated verification provider interface (`backend/app/services/verification/`).
- [ ] Clearly labeled disabled/mock provider for development until institution approves a compliant provider.
- [ ] Privacy/legal approval documentation.

## Phase 10: Offline Drafts & Enhancements — [Pending]
- [ ] IndexedDB unsent attendance draft storage & offline indicator.
- [ ] Sync queue with idempotency keys & transparent conflict resolution UI.
- [ ] Semester archiving, CR ownership transfer, performance profiling for large classes.
