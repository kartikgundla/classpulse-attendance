-- ClassPulse Migration 0001: Initial Normalized PostgreSQL Schema
-- Aligned with docs/database.md and docs/attendance-rules.md.
-- All tables are scoped for multi-institution, multi-class usage with zero hardcoded class assumptions.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------------
-- Utility trigger: maintain updated_at timestamps
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

-- ---------------------------------------------------------------------------
-- 1. Institutions
-- ---------------------------------------------------------------------------
CREATE TABLE public.institutions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name text NOT NULL CHECK (char_length(btrim(name)) > 0),
    code text,
    timezone text NOT NULL DEFAULT 'Asia/Kolkata' CHECK (char_length(btrim(timezone)) > 0),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_institutions_updated_at
    BEFORE UPDATE ON public.institutions
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 2. Profiles (mirrors auth.users; auto-created on signup)
-- ---------------------------------------------------------------------------
CREATE TABLE public.profiles (
    id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name text NOT NULL DEFAULT '',
    email text,
    avatar_url text,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_profiles_updated_at
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.profiles (id, full_name, email)
    VALUES (
        NEW.id,
        COALESCE(NEW.raw_user_meta_data ->> 'full_name', ''),
        NEW.email
    )
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ---------------------------------------------------------------------------
-- 3. Classes
-- ---------------------------------------------------------------------------
CREATE TABLE public.classes (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    institution_id uuid REFERENCES public.institutions(id) ON DELETE SET NULL,
    institution_name text NOT NULL CHECK (char_length(btrim(institution_name)) > 0),
    name text NOT NULL CHECK (char_length(btrim(name)) > 0),
    department text NOT NULL CHECK (char_length(btrim(department)) > 0),
    academic_year text NOT NULL CHECK (char_length(btrim(academic_year)) > 0),
    semester text NOT NULL CHECK (char_length(btrim(semester)) > 0),
    division text,
    attendance_threshold numeric(5, 2) NOT NULL DEFAULT 75.00
        CHECK (attendance_threshold >= 0 AND attendance_threshold <= 100),
    timezone text NOT NULL DEFAULT 'Asia/Kolkata' CHECK (char_length(btrim(timezone)) > 0),
    is_archived boolean NOT NULL DEFAULT false,
    created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_classes_created_by ON public.classes(created_by);
CREATE INDEX idx_classes_institution_id ON public.classes(institution_id);

CREATE TRIGGER trg_classes_updated_at
    BEFORE UPDATE ON public.classes
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 4. Class Memberships (RBAC source of truth)
-- ---------------------------------------------------------------------------
CREATE TABLE public.class_memberships (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    role text NOT NULL CHECK (role IN ('primary_cr', 'assistant_cr', 'student', 'faculty')),
    can_take_attendance boolean NOT NULL DEFAULT false,
    can_export_reports boolean NOT NULL DEFAULT false,
    can_manage_students boolean NOT NULL DEFAULT false,
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_class_memberships_class_user UNIQUE (class_id, user_id)
);

CREATE INDEX idx_class_memberships_user_active ON public.class_memberships(user_id, is_active);
CREATE INDEX idx_class_memberships_class_role ON public.class_memberships(class_id, role, is_active);

CREATE TRIGGER trg_class_memberships_updated_at
    BEFORE UPDATE ON public.class_memberships
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 5. Attendance Policies (1:1 per class)
-- ---------------------------------------------------------------------------
CREATE TABLE public.attendance_policies (
    class_id uuid PRIMARY KEY REFERENCES public.classes(id) ON DELETE CASCADE,
    late_credit numeric(3, 2) NOT NULL DEFAULT 1.00
        CHECK (late_credit >= 0 AND late_credit <= 1),
    excused_policy text NOT NULL DEFAULT 'exclude'
        CHECK (excused_policy IN ('exclude', 'count_as_present', 'count_as_absent')),
    allow_excused_status boolean NOT NULL DEFAULT true,
    allow_not_applicable_status boolean NOT NULL DEFAULT true,
    smart_attendance_enabled boolean NOT NULL DEFAULT false,
    face_verification_enabled boolean NOT NULL DEFAULT false,
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_attendance_policies_updated_at
    BEFORE UPDATE ON public.attendance_policies
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 6. Students (roll numbers unique per class, never globally)
-- ---------------------------------------------------------------------------
CREATE TABLE public.students (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
    roll_number text NOT NULL CHECK (char_length(btrim(roll_number)) > 0),
    full_name text NOT NULL CHECK (char_length(btrim(full_name)) > 0),
    email text,
    enrollment_number text,
    is_active boolean NOT NULL DEFAULT true,
    enrollment_effective_from date,
    inactive_effective_date date,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_students_class_roll UNIQUE (class_id, roll_number),
    CONSTRAINT chk_students_effective_dates CHECK (
        inactive_effective_date IS NULL
        OR enrollment_effective_from IS NULL
        OR inactive_effective_date >= enrollment_effective_from
    )
);

CREATE UNIQUE INDEX uq_students_class_user
    ON public.students(class_id, user_id)
    WHERE user_id IS NOT NULL;
CREATE INDEX idx_students_class_active_roll ON public.students(class_id, is_active, roll_number);
CREATE INDEX idx_students_user_id ON public.students(user_id) WHERE user_id IS NOT NULL;

CREATE TRIGGER trg_students_updated_at
    BEFORE UPDATE ON public.students
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 7. Subjects
-- ---------------------------------------------------------------------------
CREATE TABLE public.subjects (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    name text NOT NULL CHECK (char_length(btrim(name)) > 0),
    code text NOT NULL CHECK (char_length(btrim(code)) > 0),
    has_lectures boolean NOT NULL DEFAULT true,
    has_practicals boolean NOT NULL DEFAULT false,
    lecture_threshold_override numeric(5, 2)
        CHECK (lecture_threshold_override IS NULL OR (lecture_threshold_override >= 0 AND lecture_threshold_override <= 100)),
    practical_threshold_override numeric(5, 2)
        CHECK (practical_threshold_override IS NULL OR (practical_threshold_override >= 0 AND practical_threshold_override <= 100)),
    is_archived boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_subjects_class_code UNIQUE (class_id, code),
    CONSTRAINT chk_subjects_mode CHECK (has_lectures OR has_practicals)
);

CREATE INDEX idx_subjects_class_archived ON public.subjects(class_id, is_archived);

CREATE TRIGGER trg_subjects_updated_at
    BEFORE UPDATE ON public.subjects
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 8. Practical Batches (class-wide or optional subject-scoped)
-- ---------------------------------------------------------------------------
CREATE TABLE public.practical_batches (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    subject_id uuid REFERENCES public.subjects(id) ON DELETE SET NULL,
    code text NOT NULL CHECK (char_length(btrim(code)) > 0),
    name text NOT NULL CHECK (char_length(btrim(name)) > 0),
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX uq_practical_batches_scope_code
    ON public.practical_batches(
        class_id,
        COALESCE(subject_id, '00000000-0000-0000-0000-000000000000'::uuid),
        code
    );
CREATE INDEX idx_practical_batches_class_active ON public.practical_batches(class_id, is_active);

CREATE TRIGGER trg_practical_batches_updated_at
    BEFORE UPDATE ON public.practical_batches
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 9. Batch Memberships
-- ---------------------------------------------------------------------------
CREATE TABLE public.batch_memberships (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    batch_id uuid NOT NULL REFERENCES public.practical_batches(id) ON DELETE CASCADE,
    student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE CASCADE,
    joined_on date NOT NULL DEFAULT CURRENT_DATE,
    left_on date,
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_batch_memberships_batch_student UNIQUE (batch_id, student_id),
    CONSTRAINT chk_batch_memberships_dates CHECK (left_on IS NULL OR left_on >= joined_on)
);

CREATE INDEX idx_batch_memberships_batch_active ON public.batch_memberships(batch_id, is_active, student_id);
CREATE INDEX idx_batch_memberships_student_active ON public.batch_memberships(student_id, is_active);

-- ---------------------------------------------------------------------------
-- 10. Classrooms (optional room-area proximity definitions for Phase 8)
-- ---------------------------------------------------------------------------
CREATE TABLE public.classrooms (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    name text NOT NULL CHECK (char_length(btrim(name)) > 0),
    building text,
    latitude double precision CHECK (latitude IS NULL OR (latitude >= -90 AND latitude <= 90)),
    longitude double precision CHECK (longitude IS NULL OR (longitude >= -180 AND longitude <= 180)),
    radius_meters integer CHECK (radius_meters IS NULL OR (radius_meters >= 10 AND radius_meters <= 1000)),
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_classrooms_class_active ON public.classrooms(class_id, is_active);

CREATE TRIGGER trg_classrooms_updated_at
    BEFORE UPDATE ON public.classrooms
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 11. Attendance Sessions
-- ---------------------------------------------------------------------------
CREATE TABLE public.attendance_sessions (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    subject_id uuid NOT NULL REFERENCES public.subjects(id) ON DELETE RESTRICT,
    session_type text NOT NULL CHECK (session_type IN ('lecture', 'practical')),
    batch_id uuid REFERENCES public.practical_batches(id) ON DELETE RESTRICT,
    classroom_id uuid REFERENCES public.classrooms(id) ON DELETE SET NULL,
    session_date date NOT NULL,
    start_time time,
    end_time time,
    period_label text NOT NULL CHECK (char_length(btrim(period_label)) > 0),
    counting_units numeric(4, 2) NOT NULL DEFAULT 1.00
        CHECK (counting_units > 0 AND counting_units <= 12),
    topic text,
    status text NOT NULL DEFAULT 'draft'
        CHECK (status IN ('draft', 'open', 'submitted', 'locked', 'cancelled')),
    smart_mode_enabled boolean NOT NULL DEFAULT false,
    version integer NOT NULL DEFAULT 1 CHECK (version >= 1),
    idempotency_key uuid,
    created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    submitted_at timestamptz,
    locked_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT chk_session_type_batch CHECK (
        (session_type = 'practical' AND batch_id IS NOT NULL)
        OR (session_type = 'lecture' AND batch_id IS NULL)
    ),
    CONSTRAINT chk_session_time_order CHECK (
        start_time IS NULL OR end_time IS NULL OR end_time > start_time
    )
);

CREATE UNIQUE INDEX uq_sessions_no_duplicate_active
    ON public.attendance_sessions(
        class_id,
        subject_id,
        session_type,
        COALESCE(batch_id, '00000000-0000-0000-0000-000000000000'::uuid),
        session_date,
        period_label
    )
    WHERE status <> 'cancelled';

CREATE UNIQUE INDEX uq_sessions_idempotency_key
    ON public.attendance_sessions(idempotency_key)
    WHERE idempotency_key IS NOT NULL;

CREATE INDEX idx_sessions_class_date_status ON public.attendance_sessions(class_id, session_date DESC, status);
CREATE INDEX idx_sessions_class_subject_type ON public.attendance_sessions(class_id, subject_id, session_type, batch_id);

CREATE TRIGGER trg_attendance_sessions_updated_at
    BEFORE UPDATE ON public.attendance_sessions
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 12. Attendance Records (ON DELETE RESTRICT preserves student history)
-- ---------------------------------------------------------------------------
CREATE TABLE public.attendance_records (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    session_id uuid NOT NULL REFERENCES public.attendance_sessions(id) ON DELETE CASCADE,
    student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE RESTRICT,
    status text NOT NULL CHECK (status IN ('present', 'absent', 'late', 'excused', 'not_applicable')),
    source text NOT NULL DEFAULT 'manual' CHECK (source IN ('manual', 'smart_verified', 'correction')),
    note text,
    marked_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_attendance_records_session_student UNIQUE (session_id, student_id)
);

CREATE INDEX idx_attendance_records_session ON public.attendance_records(session_id);
CREATE INDEX idx_attendance_records_student_session ON public.attendance_records(student_id, session_id);

CREATE TRIGGER trg_attendance_records_updated_at
    BEFORE UPDATE ON public.attendance_records
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 13. Correction Requests
-- ---------------------------------------------------------------------------
CREATE TABLE public.correction_requests (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    session_id uuid NOT NULL REFERENCES public.attendance_sessions(id) ON DELETE CASCADE,
    student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE RESTRICT,
    existing_status text NOT NULL CHECK (existing_status IN ('present', 'absent', 'late', 'excused', 'not_applicable')),
    requested_status text NOT NULL CHECK (requested_status IN ('present', 'absent', 'late', 'excused', 'not_applicable')),
    reason text NOT NULL CHECK (char_length(btrim(reason)) >= 5),
    status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected', 'cancelled')),
    reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
    reviewer_note text,
    reviewed_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX uq_correction_requests_pending
    ON public.correction_requests(session_id, student_id)
    WHERE status = 'pending';
CREATE INDEX idx_correction_requests_class_status ON public.correction_requests(class_id, status, created_at DESC);

CREATE TRIGGER trg_correction_requests_updated_at
    BEFORE UPDATE ON public.correction_requests
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 14. Student Invitations (SHA-256 token_hash ONLY — never plaintext tokens)
-- ---------------------------------------------------------------------------
CREATE TABLE public.student_invitations (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE CASCADE,
    token_hash text NOT NULL UNIQUE CHECK (char_length(token_hash) = 64),
    expires_at timestamptz NOT NULL,
    used_at timestamptz,
    created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_student_invitations_student ON public.student_invitations(student_id);

-- ---------------------------------------------------------------------------
-- 15. Biometric Consents (no raw images or embeddings stored here)
-- ---------------------------------------------------------------------------
CREATE TABLE public.biometric_consents (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE CASCADE,
    policy_version text NOT NULL,
    status text NOT NULL CHECK (status IN ('granted', 'withdrawn', 'deletion_requested', 'deleted')),
    consented_at timestamptz,
    withdrawn_at timestamptz,
    deleted_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_biometric_consents_student_class UNIQUE (class_id, student_id)
);

CREATE TRIGGER trg_biometric_consents_updated_at
    BEFORE UPDATE ON public.biometric_consents
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 16. Verification Events (coarse outcome only — no raw coordinates/biometrics)
-- ---------------------------------------------------------------------------
CREATE TABLE public.verification_events (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    session_id uuid NOT NULL REFERENCES public.attendance_sessions(id) ON DELETE CASCADE,
    student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE RESTRICT,
    check_type text NOT NULL CHECK (check_type IN ('location', 'face', 'manual_review')),
    outcome text NOT NULL CHECK (outcome IN ('passed', 'failed', 'needs_review', 'skipped')),
    reason_code text,
    verified_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_verification_events_session ON public.verification_events(session_id, student_id);

-- ---------------------------------------------------------------------------
-- 17. Audit Logs (immutable append-only trail)
-- ---------------------------------------------------------------------------
CREATE TABLE public.audit_logs (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    class_id uuid NOT NULL REFERENCES public.classes(id) ON DELETE CASCADE,
    actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
    action text NOT NULL CHECK (char_length(btrim(action)) > 0),
    entity_type text NOT NULL CHECK (char_length(btrim(entity_type)) > 0),
    entity_id uuid,
    old_values jsonb,
    new_values jsonb,
    reason text,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_audit_logs_class_created ON public.audit_logs(class_id, created_at DESC);

CREATE OR REPLACE FUNCTION public.prevent_audit_log_mutation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'audit_logs is append-only and cannot be modified or deleted.';
END;
$$;

CREATE TRIGGER trg_audit_logs_immutable
    BEFORE UPDATE OR DELETE ON public.audit_logs
    FOR EACH ROW EXECUTE FUNCTION public.prevent_audit_log_mutation();

-- ---------------------------------------------------------------------------
-- Cross-Table Integrity Triggers (enforced even for direct SQL/RPC writes)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_batch_membership_same_class()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_batch_class uuid;
    v_student_class uuid;
BEGIN
    SELECT class_id INTO v_batch_class FROM public.practical_batches WHERE id = NEW.batch_id;
    SELECT class_id INTO v_student_class FROM public.students WHERE id = NEW.student_id;

    IF v_batch_class IS NULL OR v_student_class IS NULL OR v_batch_class <> v_student_class THEN
        RAISE EXCEPTION 'Batch and student must belong to the same class.';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_batch_membership
    BEFORE INSERT OR UPDATE ON public.batch_memberships
    FOR EACH ROW EXECUTE FUNCTION public.validate_batch_membership_same_class();

CREATE OR REPLACE FUNCTION public.validate_practical_batch_subject_class()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_subject_class uuid;
BEGIN
    IF NEW.subject_id IS NOT NULL THEN
        SELECT class_id INTO v_subject_class FROM public.subjects WHERE id = NEW.subject_id;
        IF v_subject_class IS NULL OR v_subject_class <> NEW.class_id THEN
            RAISE EXCEPTION 'Batch subject must belong to the same class.';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_practical_batch_subject
    BEFORE INSERT OR UPDATE ON public.practical_batches
    FOR EACH ROW EXECUTE FUNCTION public.validate_practical_batch_subject_class();

CREATE OR REPLACE FUNCTION public.validate_attendance_session_refs()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_subject_class uuid;
    v_batch_class uuid;
    v_batch_subject uuid;
    v_room_class uuid;
BEGIN
    SELECT class_id INTO v_subject_class FROM public.subjects WHERE id = NEW.subject_id;
    IF v_subject_class IS NULL OR v_subject_class <> NEW.class_id THEN
        RAISE EXCEPTION 'Session subject must belong to the session class.';
    END IF;

    IF NEW.batch_id IS NOT NULL THEN
        SELECT class_id, subject_id INTO v_batch_class, v_batch_subject
        FROM public.practical_batches
        WHERE id = NEW.batch_id;
        IF v_batch_class IS NULL OR v_batch_class <> NEW.class_id THEN
            RAISE EXCEPTION 'Session batch must belong to the session class.';
        END IF;
        IF v_batch_subject IS NOT NULL AND v_batch_subject <> NEW.subject_id THEN
            RAISE EXCEPTION 'Subject-scoped batch does not match session subject.';
        END IF;
    END IF;

    IF NEW.classroom_id IS NOT NULL THEN
        SELECT class_id INTO v_room_class FROM public.classrooms WHERE id = NEW.classroom_id;
        IF v_room_class IS NULL OR v_room_class <> NEW.class_id THEN
            RAISE EXCEPTION 'Session classroom must belong to the session class.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_attendance_session
    BEFORE INSERT OR UPDATE ON public.attendance_sessions
    FOR EACH ROW EXECUTE FUNCTION public.validate_attendance_session_refs();

CREATE OR REPLACE FUNCTION public.validate_attendance_record_eligibility()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_class_id uuid;
    v_session_type text;
    v_batch_id uuid;
    v_session_date date;
    v_student_class uuid;
    v_in_batch boolean;
BEGIN
    SELECT class_id, session_type, batch_id, session_date
    INTO v_class_id, v_session_type, v_batch_id, v_session_date
    FROM public.attendance_sessions
    WHERE id = NEW.session_id;

    SELECT class_id INTO v_student_class FROM public.students WHERE id = NEW.student_id;

    IF v_class_id IS NULL OR v_student_class IS NULL OR v_student_class <> v_class_id THEN
        RAISE EXCEPTION 'Student does not belong to the session class.';
    END IF;

    IF v_session_type = 'practical' THEN
        SELECT EXISTS (
            SELECT 1
            FROM public.batch_memberships bm
            WHERE bm.batch_id = v_batch_id
              AND bm.student_id = NEW.student_id
              AND bm.is_active = true
              AND bm.joined_on <= v_session_date
              AND (bm.left_on IS NULL OR bm.left_on >= v_session_date)
        ) INTO v_in_batch;

        IF NOT v_in_batch THEN
            RAISE EXCEPTION 'Student is not an eligible member of the practical batch for this session date.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_attendance_record
    BEFORE INSERT OR UPDATE ON public.attendance_records
    FOR EACH ROW EXECUTE FUNCTION public.validate_attendance_record_eligibility();
