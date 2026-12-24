# ClassPulse — Product Requirements Document

> Status legend: **[Implemented]** built and tested · **[Foundation]** scaffolded in Phase 1 · **[Planned]** scheduled in a later phase

## 1. Objective

ClassPulse is a mobile-first, multi-class Student Attendance Management System designed for Class Representatives (CRs) in diploma and college classes. It replaces error-prone manual spreadsheets with fast attendance marking, server-verified calculations, role-isolated student dashboards, and formatted Excel exports.

## 2. Scope & Non-Hardcoded Design Principles

- Support multiple institutions, classes, academic years, semesters, divisions, and configurable time zones (initial default: `Asia/Kolkata`).
- Do **not** hardcode class names (e.g., `CM6K`), colleges, semesters, student counts, roll-number formats, subjects, batches, or attendance thresholds.
- Optimize workflows and rendering for classes of ~100–120 students without imposing an artificial upper limit.
- Separate **core manual attendance** (mandatory, always reliable) from **optional smart attendance** (room-area proximity and consent-based 1:1 face verification).

## 3. User Roles

| Role | Scope & Permissions | Status |
| --- | --- | --- |
| **Primary CR** | Creates/manages class, students, subjects, batches, classrooms, sessions, attendance, exports, correction reviews, assistant CR permissions, locking/archiving, audit logs. | [Planned] |
| **Assistant CR** | Can take/view attendance and optionally export reports when granted explicit permission flags on `class_memberships`. Cannot transfer ownership, alter critical class settings, or manage roles. | [Planned] |
| **Student** | Reads **only** their own attendance, daily/monthly/semester summaries, lecture vs practical breakdowns, and low-attendance alerts; submits correction requests; optional consented smart verification. Never accesses the full class roster or other students' records. | [Planned] |
| **Faculty** (future) | Database role and permission hooks reserved; deferred until after core release. | [Planned] |

## 4. Functional Requirements

### 4.1 Class Setup & Governance — [Planned]
- Fields: class name, department, academic year, semester, institution name, optional division, attendance threshold (default configurable, e.g., `75.00%`), time zone (default `Asia/Kolkata`), active/archived status.
- Attendance policy per class controlling `late` and `excused` calculation weights, default session units, and smart-attendance toggles.

### 4.2 Student Management — [Planned]
- Manual create/edit, CSV/Excel import with preview and duplicate roll-number validation, downloadable import template.
- Search by name or roll number; sort and filter (active/inactive, batch, linked account).
- Deactivation/withdrawal marks student inactive while preserving historical attendance records (no hard deletion through normal UI when attendance exists).
- Roll numbers unique per `(class_id, roll_number)` scope.
- Secure account linking via class-issued one-time invitation codes (never raw roll-number lookup without authentication).

### 4.3 Subject Management — [Planned]
- Create, edit, archive subjects scoped to a class.
- Fields: name, code, `has_lectures`, `has_practicals`, optional lecture/practical threshold overrides.
- Do not assume every subject includes practical sessions.

### 4.4 Practical Batch Management — [Planned]
- Create flexible batches (e.g., B1, B2, B3 with custom labels).
- Batch membership supports class-wide or optional subject-scoped assignments; students may belong to multiple batches when required.
- Practical sessions strictly enforce batch eligibility: only members of the selected batch appear and are counted.

### 4.5 Attendance Sessions & Manual Marking — [Planned]
- Session types: `lecture` (full-class eligible active students) and `practical` (selected batch eligible active students).
- Fields: UUID, class, subject, type, nullable `batch_id` (required for `practical`, null for `lecture`), date, start/end time, period number/range, `counting_units` (default `1`), optional classroom, optional topic, created_by, status, timestamps.
- Session statuses: `draft`, `open`, `submitted`, `locked`, `cancelled` with validated transitions (see `attendance-rules.md`).
- Duplicate protection warns/prevents accidental identical `(class_id, subject_id, session_type, batch_id, session_date, period_label)` duplicates without blocking legitimate multiple lectures of the same subject on the same day.
- Mobile-first fast marking: mark all present, tap-to-toggle absent/late/excused, search by roll number, real-time counts, undo unsaved edits, confirm before atomic submission, edit/reopen per permissions.

### 4.6 Calculations & Analytics — [Planned]
- Centralized backend calculation engine shared by dashboard summaries and Excel reports.
- Formula, rounding, eligibility, `late`/`excused` policy, and edge-case rules are defined in [attendance-rules.md](./attendance-rules.md).

### 4.7 Student Dashboard & Correction Requests — [Planned]
- Secure login via Supabase Auth.
- Today's attendance, date calendar, daily history, subject-wise, lecture vs practical, monthly, semester summaries, low-attendance warnings, last-updated timestamp.
- Color tokens: Present (green), Absent (red), Late (amber), Excused (neutral/blue), Not conducted (neutral).
- Correction requests with `pending`, `approved`, `rejected`, `cancelled` lifecycle; approvals update attendance atomically and write audit logs.

### 4.8 Excel Report Generation — [Planned]
- Backend OpenPyXL `.xlsx` export supporting filters: entire class, student, subject, lecture-only, practical-only, specific batch, month, custom date range, semester, low-attendance list.
- 9-sheet workbook: Class Summary, Lecture Attendance, Practical Attendance, Subject Summary, Batch Summary, Student-wise Summary, Monthly Summary, Low Attendance / Defaulter List, Session Register.
- Consistent abbreviations (`P`, `A`, `L`, `E`, `N/A`), college-style headers, frozen panes, auto-filters, borders, conditional formatting, print layout, accurate values matching database calculations.
- Full-class exports restricted strictly to authorized CR/Assistant CR roles.

### 4.9 Optional Smart Attendance — [Planned]
- **Room-area control (Phase 8):** Classroom definitions, explicit permission prompt, approximate GPS evidence with configurable tolerance, no background tracking or raw coordinate retention beyond verification evaluation, manual fallback, documented indoor GPS limitations. Future Wi-Fi/beacon hooks documented as infrastructure-dependent.
- **Face verification (Phase 9):** Feature-flagged, institution-approved only, 1:1 verification against consenting student's enrolled reference, non-biometric alternative always available, consent withdrawal and deletion workflow, isolated provider interface, disabled/clearly labeled mock provider until approved.

### 4.10 Audit Logs — [Planned]
- Immutable append-only audit trail for session/attendance lifecycle, student deactivation, batch changes, role updates, correction approvals/rejections, and smart-verification reviews. No secrets, tokens, or raw biometric data.

### 4.11 PWA & Offline Drafts — [Foundation / Planned]
- Installable React PWA (Phase 7).
- IndexedDB local drafts, offline indicator, idempotency keys, and conflict review queue (Phase 10). No auth secrets or biometric data in IndexedDB.

## 5. Non-Functional Requirements

- **Security:** Supabase Auth JWT verification on FastAPI, class-level RBAC, PostgreSQL RLS, no secret keys in frontend, restricted CORS, parameterized queries, input validation, audit logging, rate limiting on sensitive public routes.
- **Performance:** Indexed queries, pagination, bulk atomic attendance writes, fast mobile load, efficient OpenPyXL streaming/generation for 100–120+ student classes.
- **Reliability:** Atomic transactions for submission and correction approval, retry-safe idempotency keys, graceful empty/loading/error states.
- **Maintainability:** Strict TypeScript, Ruff linting/formatting, Pytest unit/security/Excel tests, version-controlled SQL migrations, GitHub Actions CI.
