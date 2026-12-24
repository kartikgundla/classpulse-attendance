# ClassPulse — PostgreSQL Database Design

> Status: **Design Complete (Phase 0)**. Version-controlled SQL migrations will be created under `supabase/migrations/` in **Phase 2**.

## 1. Entity-Relationship Diagram

```mermaid
erDiagram
    institutions ||--o{ classes : "offers"
    profiles ||--o{ class_memberships : "has"
    classes ||--o{ class_memberships : "grants"
    classes ||--|| attendance_policies : "configures"
    classes ||--o{ students : "enrolls"
    profiles ||--o| students : "links_to"
    classes ||--o{ subjects : "contains"
    classes ||--o{ practical_batches : "organizes"
    subjects ||--o{ practical_batches : "optional_scope"
    practical_batches ||--o{ batch_memberships : "includes"
    students ||--o{ batch_memberships : "joins"
    classes ||--o{ classrooms : "defines"
    classes ||--o{ attendance_sessions : "tracks"
    subjects ||--o{ attendance_sessions : "covers"
    practical_batches ||--o{ attendance_sessions : "optional_batch"
    classrooms ||--o{ attendance_sessions : "optional_room"
    attendance_sessions ||--o{ attendance_records : "contains"
    students ||--o{ attendance_records : "marked_in"
    attendance_sessions ||--o{ correction_requests : "referenced_by"
    students ||--o{ correction_requests : "submits"
    classes ||--o{ student_invitations : "issues"
    students ||--o{ student_invitations : "claimed_by"
    students ||--o{ biometric_consents : "grants"
    attendance_sessions ||--o{ verification_events : "verifies"
    students ||--o{ verification_events : "attempts"
    classes ||--o{ audit_logs : "records"

    institutions {
        uuid id PK
        text name
        text code
        text timezone
        timestamptz created_at
    }
    profiles {
        uuid id PK "FK auth.users.id"
        text full_name
        text email
        text avatar_url
        timestamptz created_at
        timestamptz updated_at
    }
    classes {
        uuid id PK
        uuid institution_id FK
        text name
        text department
        text academic_year
        text semester
        text division "nullable"
        numeric attendance_threshold
        text timezone
        boolean is_archived
        uuid created_by FK
        timestamptz created_at
        timestamptz updated_at
    }
    class_memberships {
        uuid id PK
        uuid class_id FK
        uuid user_id FK
        text role "primary_cr|assistant_cr|student|faculty"
        boolean can_take_attendance
        boolean can_export_reports
        boolean can_manage_students
        boolean is_active
        timestamptz created_at
    }
    attendance_policies {
        uuid class_id PK "FK classes.id"
        numeric late_credit "0.0..1.0"
        text excused_policy "exclude|count_as_present|count_as_absent"
        boolean allow_excused_status
        boolean allow_not_applicable_status
        boolean smart_attendance_enabled
        boolean face_verification_enabled
        timestamptz updated_at
    }
    students {
        uuid id PK
        uuid class_id FK
        uuid user_id FK "nullable, linked auth user"
        text roll_number
        text full_name
        text email "nullable"
        text enrollment_number "nullable"
        boolean is_active
        date enrollment_effective_from "nullable"
        date inactive_effective_date "nullable"
        timestamptz created_at
        timestamptz updated_at
    }
    subjects {
        uuid id PK
        uuid class_id FK
        text name
        text code
        boolean has_lectures
        boolean has_practicals
        numeric lecture_threshold_override "nullable"
        numeric practical_threshold_override "nullable"
        boolean is_archived
        timestamptz created_at
    }
    practical_batches {
        uuid id PK
        uuid class_id FK
        uuid subject_id FK "nullable, null = class-wide"
        text code "e.g. B1"
        text name
        boolean is_active
        timestamptz created_at
    }
    batch_memberships {
        uuid id PK
        uuid batch_id FK
        uuid student_id FK
        date joined_on
        date left_on "nullable"
        boolean is_active
    }
    classrooms {
        uuid id PK
        uuid class_id FK
        text name
        text building "nullable"
        double latitude "nullable"
        double longitude "nullable"
        integer radius_meters "nullable"
        boolean is_active
    }
    attendance_sessions {
        uuid id PK
        uuid class_id FK
        uuid subject_id FK
        text session_type "lecture|practical"
        uuid batch_id FK "nullable; required if practical"
        uuid classroom_id FK "nullable"
        date session_date
        time start_time "nullable"
        time end_time "nullable"
        text period_label
        numeric counting_units "default 1"
        text topic "nullable"
        text status "draft|open|submitted|locked|cancelled"
        boolean smart_mode_enabled
        integer version "optimistic concurrency"
        uuid idempotency_key "nullable unique"
        uuid created_by FK
        timestamptz submitted_at "nullable"
        timestamptz locked_at "nullable"
        timestamptz created_at
        timestamptz updated_at
    }
    attendance_records {
        uuid id PK
        uuid session_id FK
        uuid student_id FK
        text status "present|absent|late|excused|not_applicable"
        text source "manual|smart_verified|correction"
        text note "nullable"
        uuid marked_by FK
        timestamptz created_at
        timestamptz updated_at
    }
    correction_requests {
        uuid id PK
        uuid class_id FK
        uuid session_id FK
        uuid student_id FK
        text existing_status
        text requested_status
        text reason
        text status "pending|approved|rejected|cancelled"
        uuid reviewed_by FK "nullable"
        text reviewer_note "nullable"
        timestamptz reviewed_at "nullable"
        timestamptz created_at
    }
    student_invitations {
        uuid id PK
        uuid class_id FK
        uuid student_id FK
        text token_hash "SHA-256 hash only"
        timestamptz expires_at
        timestamptz used_at "nullable"
        uuid created_by FK
        timestamptz created_at
    }
    biometric_consents {
        uuid id PK
        uuid class_id FK
        uuid student_id FK
        text policy_version
        text status "granted|withdrawn|deletion_requested|deleted"
        timestamptz consented_at "nullable"
        timestamptz withdrawn_at "nullable"
        timestamptz deleted_at "nullable"
    }
    verification_events {
        uuid id PK
        uuid class_id FK
        uuid session_id FK
        uuid student_id FK
        text check_type "location|face|manual_review"
        text outcome "passed|failed|needs_review|skipped"
        text reason_code "no raw coords/biometrics"
        timestamptz verified_at
    }
    audit_logs {
        uuid id PK
        uuid class_id FK
        uuid actor_id FK
        text action
        text entity_type
        uuid entity_id
        jsonb old_values "sanitized"
        jsonb new_values "sanitized"
        text reason "nullable"
        timestamptz created_at
    }
```

## 2. Core Constraints & Data Integrity Rules

| Table | Constraint / Index | Purpose |
| --- | --- | --- |
| `classes` | `CHECK (attendance_threshold >= 0 AND attendance_threshold <= 100)` | Valid percentage range. |
| `class_memberships` | `UNIQUE (class_id, user_id)` | One role assignment per user per class; index on `(user_id, is_active)`. |
| `students` | `UNIQUE (class_id, roll_number)` | Roll numbers unique per class, never globally. Partial unique index on `(class_id, user_id) WHERE user_id IS NOT NULL`. |
| `students` | `ON DELETE RESTRICT` from `attendance_records` | Prevents deleting students with attendance history. |
| `subjects` | `UNIQUE (class_id, code)` | Unique subject code per class; `CHECK (has_lectures OR has_practicals)`. |
| `practical_batches` | `UNIQUE (class_id, code)` (or `(class_id, COALESCE(subject_id, '00000000-0000-0000-0000-000000000000'), code)`) | Prevents duplicate batch codes within the same scope. |
| `batch_memberships` | `UNIQUE (batch_id, student_id)` | Avoids duplicate membership rows; index on `(student_id, is_active)`. |
| `attendance_sessions` | `CHECK ((session_type = 'practical' AND batch_id IS NOT NULL) OR (session_type = 'lecture' AND batch_id IS NULL))` | Enforces practical batch requirement at database level. |
| `attendance_sessions` | `CHECK (counting_units > 0 AND counting_units <= 12)` | Prevents zero/negative/absurd weights. |
| `attendance_sessions` | `UNIQUE (class_id, subject_id, session_type, COALESCE(batch_id, nil_uuid), session_date, period_label) WHERE status <> 'cancelled'` | Blocks accidental duplicate sessions while allowing multiple periods of the same subject on the same day. |
| `attendance_sessions` | `UNIQUE (idempotency_key) WHERE idempotency_key IS NOT NULL` | Retry-safe session creation/submission. |
| `attendance_records` | `UNIQUE (session_id, student_id)` | Exactly one attendance record per student per session. |
| `correction_requests` | Partial `UNIQUE (session_id, student_id) WHERE status = 'pending'` | One pending correction request per student per session. |
| `student_invitations` | Store **only** `token_hash` (SHA-256) | Never store plain-text onboarding tokens/PINs. |
| `verification_events` | Store outcome + coarse `reason_code` only | Avoids retaining raw GPS coordinates or biometric vectors. |
| `audit_logs` | Append-only (no `UPDATE`/`DELETE` policies for app roles) | Tamper-evident history. |

## 3. Cross-Table Integrity Strategy

PostgreSQL `CHECK` constraints cannot inspect sibling tables. Therefore, the following invariants are enforced via `SECURITY DEFINER` RPCs / triggers **and** FastAPI service validation inside atomic transactions:

1. `attendance_sessions.subject_id` belongs to `attendance_sessions.class_id`.
2. `attendance_sessions.batch_id` (when set) belongs to `attendance_sessions.class_id` (and matches `subject_id` if batch is subject-scoped).
3. `attendance_records.student_id` belongs to the session's class and, for `practical` sessions, is an active member of `session.batch_id` (respecting `joined_on` / `left_on` if populated).
4. `batch_memberships.student_id` and `batch_memberships.batch_id` belong to the same `class_id`.
5. `correction_requests` approval updates `attendance_records` and appends `audit_logs` in a single transaction.

## 4. Row Level Security (RLS) Design

RLS is **enabled on all tables** in `public` with default deny.

- **Helper functions** (STABLE, `SECURITY DEFINER`, safe `search_path = ''`):
  - `is_class_member(p_class_id uuid) -> boolean`
  - `has_class_role(p_class_id uuid, p_roles text[]) -> boolean`
  - `current_student_id(p_class_id uuid) -> uuid`
- **Student isolation:**
  - `students`: student sees only their own row (`user_id = auth.uid()`). Never sees classmates.
  - `attendance_records`: student sees only rows where `student_id = current_student_id(session.class_id)` and session status is `submitted` or `locked`. Zero write policies for students.
  - `attendance_sessions`: student sees only sessions relevant to their class/batch with status `submitted`/`locked` (or `open` if `smart_mode_enabled = true`).
  - `correction_requests`: student can `SELECT`/`INSERT` only their own rows; can cancel own `pending` request. Cannot approve/reject.
- **CR / Assistant CR:**
  - Scoped strictly by `has_class_role(class_id, ARRAY['primary_cr','assistant_cr'])`.
  - Administrative writes (class settings, ownership transfer, role management, policy changes, locking/reopening) restricted to `primary_cr` unless explicitly delegated via permission booleans.
- **Audit logs:** `SELECT` only for `primary_cr` (and authorized viewers); `INSERT` via server/RPC only; **no** `UPDATE`/`DELETE`.

## 5. Performance Indexes (100–120+ Students/Class)

- `students(class_id, is_active, roll_number)`
- `attendance_sessions(class_id, session_date DESC, status)`
- `attendance_sessions(class_id, subject_id, session_type, batch_id)`
- `attendance_records(session_id)` and `attendance_records(student_id, session_id)`
- `batch_memberships(batch_id, is_active, student_id)` and `batch_memberships(student_id, is_active)`
- `correction_requests(class_id, status, created_at DESC)`
- `audit_logs(class_id, created_at DESC)`

## 6. Design Notes & Trade-Offs

- **Single `institutions` table** keeps multi-college scaling clean without requiring separate deployments; `classes.institution_id` may be nullable during quick CR onboarding while `institution_name` snapshot or relation is resolved.
- **`biometric_embeddings` intentionally omitted** from v1 schema until institutional approval, privacy review, and encrypted isolated storage architecture are finalized. Only `biometric_consents` and non-biometric `verification_events` are modeled initially.
