-- ClassPulse Migration 0002: Row Level Security (RLS) Policies & Atomic RPCs
-- Default-deny posture on every public table. Students can never view classmates
-- or modify attendance records. Cross-class access is strictly isolated.

-- ---------------------------------------------------------------------------
-- Helper functions (STABLE, SECURITY DEFINER, empty search_path)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_class_member(p_class_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.class_memberships cm
        WHERE cm.class_id = p_class_id
          AND cm.user_id = auth.uid()
          AND cm.is_active = true
    );
$$;

CREATE OR REPLACE FUNCTION public.has_class_role(p_class_id uuid, p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.class_memberships cm
        WHERE cm.class_id = p_class_id
          AND cm.user_id = auth.uid()
          AND cm.is_active = true
          AND cm.role = ANY(p_roles)
    );
$$;

CREATE OR REPLACE FUNCTION public.has_class_permission(p_class_id uuid, p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.class_memberships cm
        WHERE cm.class_id = p_class_id
          AND cm.user_id = auth.uid()
          AND cm.is_active = true
          AND (
              cm.role = 'primary_cr'
              OR (cm.role = 'assistant_cr' AND p_permission = 'take_attendance' AND cm.can_take_attendance)
              OR (cm.role = 'assistant_cr' AND p_permission = 'export_reports' AND cm.can_export_reports)
              OR (cm.role = 'assistant_cr' AND p_permission = 'manage_students' AND cm.can_manage_students)
          )
    );
$$;

CREATE OR REPLACE FUNCTION public.current_student_id(p_class_id uuid)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT s.id
    FROM public.students s
    WHERE s.class_id = p_class_id
      AND s.user_id = auth.uid()
    LIMIT 1;
$$;

-- ---------------------------------------------------------------------------
-- Enable RLS on ALL 17 public tables
-- ---------------------------------------------------------------------------
ALTER TABLE public.institutions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.classes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.class_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.students ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subjects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.practical_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.batch_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.classrooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.correction_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.biometric_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.verification_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- Policies: profiles
-- ---------------------------------------------------------------------------
CREATE POLICY profiles_select_own ON public.profiles
    FOR SELECT TO authenticated
    USING (id = auth.uid());

CREATE POLICY profiles_update_own ON public.profiles
    FOR UPDATE TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- ---------------------------------------------------------------------------
-- Policies: institutions (authenticated users may read)
-- ---------------------------------------------------------------------------
CREATE POLICY institutions_select_authenticated ON public.institutions
    FOR SELECT TO authenticated
    USING (true);

-- ---------------------------------------------------------------------------
-- Policies: classes
-- ---------------------------------------------------------------------------
CREATE POLICY classes_select_member ON public.classes
    FOR SELECT TO authenticated
    USING (public.is_class_member(id));

CREATE POLICY classes_update_primary_cr ON public.classes
    FOR UPDATE TO authenticated
    USING (public.has_class_role(id, ARRAY['primary_cr']))
    WITH CHECK (public.has_class_role(id, ARRAY['primary_cr']));

-- Creation goes through RPC create_class_with_owner() so ownership + policy are atomic.

-- ---------------------------------------------------------------------------
-- Policies: class_memberships
-- ---------------------------------------------------------------------------
CREATE POLICY class_memberships_select_self_or_cr ON public.class_memberships
    FOR SELECT TO authenticated
    USING (
        user_id = auth.uid()
        OR public.has_class_role(class_id, ARRAY['primary_cr'])
    );

CREATE POLICY class_memberships_manage_primary_cr ON public.class_memberships
    FOR ALL TO authenticated
    USING (public.has_class_role(class_id, ARRAY['primary_cr']))
    WITH CHECK (public.has_class_role(class_id, ARRAY['primary_cr']));

-- ---------------------------------------------------------------------------
-- Policies: attendance_policies
-- ---------------------------------------------------------------------------
CREATE POLICY attendance_policies_select_member ON public.attendance_policies
    FOR SELECT TO authenticated
    USING (public.is_class_member(class_id));

CREATE POLICY attendance_policies_update_primary_cr ON public.attendance_policies
    FOR UPDATE TO authenticated
    USING (public.has_class_role(class_id, ARRAY['primary_cr']))
    WITH CHECK (public.has_class_role(class_id, ARRAY['primary_cr']));

-- ---------------------------------------------------------------------------
-- Policies: students (STRICT student self-isolation)
-- ---------------------------------------------------------------------------
CREATE POLICY students_select_self_or_staff ON public.students
    FOR SELECT TO authenticated
    USING (
        user_id = auth.uid()
        OR public.has_class_role(class_id, ARRAY['primary_cr', 'assistant_cr', 'faculty'])
    );

CREATE POLICY students_insert_authorized ON public.students
    FOR INSERT TO authenticated
    WITH CHECK (public.has_class_permission(class_id, 'manage_students'));

CREATE POLICY students_update_authorized ON public.students
    FOR UPDATE TO authenticated
    USING (public.has_class_permission(class_id, 'manage_students'))
    WITH CHECK (public.has_class_permission(class_id, 'manage_students'));

-- Hard delete intentionally has NO policy for regular roles.

-- ---------------------------------------------------------------------------
-- Policies: subjects
-- ---------------------------------------------------------------------------
CREATE POLICY subjects_select_member ON public.subjects
    FOR SELECT TO authenticated
    USING (public.is_class_member(class_id));

CREATE POLICY subjects_manage_primary_cr ON public.subjects
    FOR ALL TO authenticated
    USING (public.has_class_role(class_id, ARRAY['primary_cr']))
    WITH CHECK (public.has_class_role(class_id, ARRAY['primary_cr']));

-- ---------------------------------------------------------------------------
-- Policies: practical_batches
-- ---------------------------------------------------------------------------
CREATE POLICY practical_batches_select_member ON public.practical_batches
    FOR SELECT TO authenticated
    USING (public.is_class_member(class_id));

CREATE POLICY practical_batches_manage_primary_cr ON public.practical_batches
    FOR ALL TO authenticated
    USING (public.has_class_role(class_id, ARRAY['primary_cr']))
    WITH CHECK (public.has_class_role(class_id, ARRAY['primary_cr']));

-- ---------------------------------------------------------------------------
-- Policies: batch_memberships
-- ---------------------------------------------------------------------------
CREATE POLICY batch_memberships_select_self_or_staff ON public.batch_memberships
    FOR SELECT TO authenticated
    USING (
        EXISTS (
            SELECT 1
            FROM public.practical_batches pb
            WHERE pb.id = batch_memberships.batch_id
              AND (
                  public.has_class_role(pb.class_id, ARRAY['primary_cr', 'assistant_cr', 'faculty'])
                  OR batch_memberships.student_id = public.current_student_id(pb.class_id)
              )
        )
    );

CREATE POLICY batch_memberships_manage_authorized ON public.batch_memberships
    FOR ALL TO authenticated
    USING (
        EXISTS (
            SELECT 1
            FROM public.practical_batches pb
            WHERE pb.id = batch_memberships.batch_id
              AND public.has_class_permission(pb.class_id, 'manage_students')
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1
            FROM public.practical_batches pb
            WHERE pb.id = batch_memberships.batch_id
              AND public.has_class_permission(pb.class_id, 'manage_students')
        )
    );

-- ---------------------------------------------------------------------------
-- Policies: classrooms
-- ---------------------------------------------------------------------------
CREATE POLICY classrooms_select_member ON public.classrooms
    FOR SELECT TO authenticated
    USING (public.is_class_member(class_id));

CREATE POLICY classrooms_manage_primary_cr ON public.classrooms
    FOR ALL TO authenticated
    USING (public.has_class_role(class_id, ARRAY['primary_cr']))
    WITH CHECK (public.has_class_role(class_id, ARRAY['primary_cr']));

-- ---------------------------------------------------------------------------
-- Policies: attendance_sessions
-- Students only see finalized sessions (or open smart sessions) relevant to them.
-- ---------------------------------------------------------------------------
CREATE POLICY sessions_select_staff_or_eligible_student ON public.attendance_sessions
    FOR SELECT TO authenticated
    USING (
        public.has_class_role(class_id, ARRAY['primary_cr', 'assistant_cr', 'faculty'])
        OR (
            public.is_class_member(class_id)
            AND (
                status IN ('submitted', 'locked')
                OR (status = 'open' AND smart_mode_enabled = true)
            )
            AND (
                session_type = 'lecture'
                OR EXISTS (
                    SELECT 1
                    FROM public.batch_memberships bm
                    WHERE bm.batch_id = attendance_sessions.batch_id
                      AND bm.student_id = public.current_student_id(attendance_sessions.class_id)
                      AND bm.is_active = true
                )
            )
        )
    );

CREATE POLICY sessions_insert_authorized ON public.attendance_sessions
    FOR INSERT TO authenticated
    WITH CHECK (public.has_class_permission(class_id, 'take_attendance'));

CREATE POLICY sessions_update_authorized ON public.attendance_sessions
    FOR UPDATE TO authenticated
    USING (
        public.has_class_role(class_id, ARRAY['primary_cr'])
        OR (
            status IN ('draft', 'open')
            AND public.has_class_permission(class_id, 'take_attendance')
        )
    )
    WITH CHECK (
        public.has_class_role(class_id, ARRAY['primary_cr'])
        OR (
            status IN ('draft', 'open', 'submitted')
            AND public.has_class_permission(class_id, 'take_attendance')
        )
    );

-- ---------------------------------------------------------------------------
-- Policies: attendance_records (ZERO direct writes for students)
-- ---------------------------------------------------------------------------
CREATE POLICY attendance_records_select_self_or_staff ON public.attendance_records
    FOR SELECT TO authenticated
    USING (
        EXISTS (
            SELECT 1
            FROM public.attendance_sessions s
            WHERE s.id = attendance_records.session_id
              AND (
                  public.has_class_role(s.class_id, ARRAY['primary_cr', 'assistant_cr', 'faculty'])
                  OR (
                      s.status IN ('submitted', 'locked')
                      AND attendance_records.student_id = public.current_student_id(s.class_id)
                  )
              )
        )
    );

CREATE POLICY attendance_records_insert_authorized ON public.attendance_records
    FOR INSERT TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1
            FROM public.attendance_sessions s
            WHERE s.id = attendance_records.session_id
              AND s.status IN ('draft', 'open')
              AND public.has_class_permission(s.class_id, 'take_attendance')
        )
    );

CREATE POLICY attendance_records_update_authorized ON public.attendance_records
    FOR UPDATE TO authenticated
    USING (
        EXISTS (
            SELECT 1
            FROM public.attendance_sessions s
            WHERE s.id = attendance_records.session_id
              AND (
                  public.has_class_role(s.class_id, ARRAY['primary_cr'])
                  OR (
                      s.status IN ('draft', 'open')
                      AND public.has_class_permission(s.class_id, 'take_attendance')
                  )
              )
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1
            FROM public.attendance_sessions s
            WHERE s.id = attendance_records.session_id
              AND (
                  public.has_class_role(s.class_id, ARRAY['primary_cr'])
                  OR (
                      s.status IN ('draft', 'open')
                      AND public.has_class_permission(s.class_id, 'take_attendance')
                  )
              )
        )
    );

-- ---------------------------------------------------------------------------
-- Policies: correction_requests
-- ---------------------------------------------------------------------------
CREATE POLICY correction_requests_select_self_or_cr ON public.correction_requests
    FOR SELECT TO authenticated
    USING (
        student_id = public.current_student_id(class_id)
        OR public.has_class_role(class_id, ARRAY['primary_cr', 'assistant_cr'])
    );

CREATE POLICY correction_requests_insert_student ON public.correction_requests
    FOR INSERT TO authenticated
    WITH CHECK (
        student_id = public.current_student_id(class_id)
        AND status = 'pending'
    );

CREATE POLICY correction_requests_cancel_own ON public.correction_requests
    FOR UPDATE TO authenticated
    USING (
        student_id = public.current_student_id(class_id)
        AND status = 'pending'
    )
    WITH CHECK (
        student_id = public.current_student_id(class_id)
        AND status = 'cancelled'
    );

-- Approval / rejection happens atomically via review_correction_request() RPC.

-- ---------------------------------------------------------------------------
-- Policies: student_invitations (Primary CR only)
-- ---------------------------------------------------------------------------
CREATE POLICY student_invitations_manage_primary_cr ON public.student_invitations
    FOR ALL TO authenticated
    USING (public.has_class_role(class_id, ARRAY['primary_cr']))
    WITH CHECK (public.has_class_role(class_id, ARRAY['primary_cr']));

-- ---------------------------------------------------------------------------
-- Policies: biometric_consents
-- ---------------------------------------------------------------------------
CREATE POLICY biometric_consents_select_self_or_primary_cr ON public.biometric_consents
    FOR SELECT TO authenticated
    USING (
        student_id = public.current_student_id(class_id)
        OR public.has_class_role(class_id, ARRAY['primary_cr'])
    );

CREATE POLICY biometric_consents_upsert_own ON public.biometric_consents
    FOR INSERT TO authenticated
    WITH CHECK (student_id = public.current_student_id(class_id));

CREATE POLICY biometric_consents_update_own ON public.biometric_consents
    FOR UPDATE TO authenticated
    USING (student_id = public.current_student_id(class_id))
    WITH CHECK (student_id = public.current_student_id(class_id));

-- ---------------------------------------------------------------------------
-- Policies: verification_events (read-only for self & authorized CR)
-- ---------------------------------------------------------------------------
CREATE POLICY verification_events_select_self_or_cr ON public.verification_events
    FOR SELECT TO authenticated
    USING (
        student_id = public.current_student_id(class_id)
        OR public.has_class_role(class_id, ARRAY['primary_cr', 'assistant_cr'])
    );

-- ---------------------------------------------------------------------------
-- Policies: audit_logs (read-only for Primary CR; append via server/RPC only)
-- ---------------------------------------------------------------------------
CREATE POLICY audit_logs_select_primary_cr ON public.audit_logs
    FOR SELECT TO authenticated
    USING (public.has_class_role(class_id, ARRAY['primary_cr']));

-- ---------------------------------------------------------------------------
-- Atomic RPC Functions
-- ---------------------------------------------------------------------------

-- 1. Create a class together with default policy, primary_cr membership, and audit entry.
CREATE OR REPLACE FUNCTION public.create_class_with_owner(
    p_institution_name text,
    p_name text,
    p_department text,
    p_academic_year text,
    p_semester text,
    p_division text DEFAULT NULL,
    p_attendance_threshold numeric DEFAULT 75.00,
    p_timezone text DEFAULT 'Asia/Kolkata'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_class_id uuid;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    INSERT INTO public.classes (
        institution_name, name, department, academic_year, semester,
        division, attendance_threshold, timezone, created_by
    )
    VALUES (
        p_institution_name, p_name, p_department, p_academic_year, p_semester,
        p_division, p_attendance_threshold, p_timezone, v_user_id
    )
    RETURNING id INTO v_class_id;

    INSERT INTO public.attendance_policies (class_id)
    VALUES (v_class_id);

    INSERT INTO public.class_memberships (
        class_id, user_id, role,
        can_take_attendance, can_export_reports, can_manage_students
    )
    VALUES (v_class_id, v_user_id, 'primary_cr', true, true, true);

    INSERT INTO public.audit_logs (class_id, actor_id, action, entity_type, entity_id, new_values)
    VALUES (
        v_class_id, v_user_id, 'class.created', 'class', v_class_id,
        jsonb_build_object('name', p_name, 'semester', p_semester, 'academic_year', p_academic_year)
    );

    RETURN v_class_id;
END;
$$;

-- 2. Accept a one-time SHA-256-hashed student invitation and link auth.uid().
CREATE OR REPLACE FUNCTION public.accept_student_invitation(p_token_hash text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_invite public.student_invitations%ROWTYPE;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT * INTO v_invite
    FROM public.student_invitations
    WHERE token_hash = p_token_hash
      AND used_at IS NULL
      AND expires_at > now()
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invitation is invalid, expired, or already used.';
    END IF;

    UPDATE public.students
    SET user_id = v_user_id
    WHERE id = v_invite.student_id
      AND user_id IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Student record is already linked to an account.';
    END IF;

    INSERT INTO public.class_memberships (class_id, user_id, role)
    VALUES (v_invite.class_id, v_user_id, 'student')
    ON CONFLICT (class_id, user_id) DO UPDATE SET is_active = true;

    UPDATE public.student_invitations
    SET used_at = now()
    WHERE id = v_invite.id;

    INSERT INTO public.audit_logs (class_id, actor_id, action, entity_type, entity_id, new_values)
    VALUES (
        v_invite.class_id, v_user_id, 'student.account_linked', 'student', v_invite.student_id,
        jsonb_build_object('invitation_id', v_invite.id)
    );

    RETURN v_invite.student_id;
END;
$$;

-- 3. Atomically save & submit attendance records for a session.
CREATE OR REPLACE FUNCTION public.submit_attendance_session(
    p_session_id uuid,
    p_records jsonb,
    p_idempotency_key uuid DEFAULT NULL
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_session public.attendance_sessions%ROWTYPE;
    v_item jsonb;
    v_count integer := 0;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT * INTO v_session
    FROM public.attendance_sessions
    WHERE id = p_session_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Attendance session not found.';
    END IF;

    IF NOT public.has_class_permission(v_session.class_id, 'take_attendance') THEN
        RAISE EXCEPTION 'Not authorized to submit attendance for this class.';
    END IF;

    IF v_session.status NOT IN ('draft', 'open') THEN
        IF p_idempotency_key IS NOT NULL AND v_session.idempotency_key = p_idempotency_key THEN
            RETURN 0;
        END IF;
        RAISE EXCEPTION 'Session status "%" cannot be submitted.', v_session.status;
    END IF;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_records)
    LOOP
        INSERT INTO public.attendance_records (session_id, student_id, status, source, note, marked_by)
        VALUES (
            p_session_id,
            (v_item ->> 'student_id')::uuid,
            v_item ->> 'status',
            COALESCE(v_item ->> 'source', 'manual'),
            v_item ->> 'note',
            v_user_id
        )
        ON CONFLICT (session_id, student_id) DO UPDATE SET
            status = EXCLUDED.status,
            source = EXCLUDED.source,
            note = EXCLUDED.note,
            marked_by = EXCLUDED.marked_by,
            updated_at = now();
        v_count := v_count + 1;
    END LOOP;

    UPDATE public.attendance_sessions
    SET status = 'submitted',
        submitted_at = now(),
        version = version + 1,
        idempotency_key = COALESCE(p_idempotency_key, idempotency_key)
    WHERE id = p_session_id;

    INSERT INTO public.audit_logs (class_id, actor_id, action, entity_type, entity_id, new_values)
    VALUES (
        v_session.class_id, v_user_id, 'attendance.submitted', 'attendance_session', p_session_id,
        jsonb_build_object('record_count', v_count, 'previous_status', v_session.status)
    );

    RETURN v_count;
END;
$$;

-- 4. Atomically approve or reject a correction request and write audit log.
CREATE OR REPLACE FUNCTION public.review_correction_request(
    p_request_id uuid,
    p_decision text,
    p_reviewer_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_req public.correction_requests%ROWTYPE;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_decision NOT IN ('approved', 'rejected') THEN
        RAISE EXCEPTION 'Decision must be "approved" or "rejected".';
    END IF;

    SELECT * INTO v_req
    FROM public.correction_requests
    WHERE id = p_request_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Correction request not found.';
    END IF;

    IF NOT public.has_class_role(v_req.class_id, ARRAY['primary_cr']) THEN
        RAISE EXCEPTION 'Only the Primary CR can review correction requests.';
    END IF;

    IF v_req.status <> 'pending' THEN
        RAISE EXCEPTION 'Correction request is already finalized.';
    END IF;

    UPDATE public.correction_requests
    SET status = p_decision,
        reviewed_by = v_user_id,
        reviewer_note = p_reviewer_note,
        reviewed_at = now()
    WHERE id = p_request_id;

    IF p_decision = 'approved' THEN
        INSERT INTO public.attendance_records (session_id, student_id, status, source, note, marked_by)
        VALUES (v_req.session_id, v_req.student_id, v_req.requested_status, 'correction', p_reviewer_note, v_user_id)
        ON CONFLICT (session_id, student_id) DO UPDATE SET
            status = EXCLUDED.status,
            source = 'correction',
            note = COALESCE(EXCLUDED.note, public.attendance_records.note),
            marked_by = EXCLUDED.marked_by,
            updated_at = now();
    END IF;

    INSERT INTO public.audit_logs (
        class_id, actor_id, action, entity_type, entity_id, old_values, new_values, reason
    )
    VALUES (
        v_req.class_id, v_user_id, 'correction.' || p_decision, 'correction_request', p_request_id,
        jsonb_build_object('status', v_req.existing_status),
        jsonb_build_object('status', v_req.requested_status, 'decision', p_decision),
        p_reviewer_note
    );
END;
$$;

-- Restrict RPC execution strictly to authenticated users (not anon/public)
REVOKE ALL ON FUNCTION public.create_class_with_owner(text, text, text, text, text, text, numeric, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.accept_student_invitation(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.submit_attendance_session(uuid, jsonb, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.review_correction_request(uuid, text, text) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.create_class_with_owner(text, text, text, text, text, text, numeric, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.accept_student_invitation(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_attendance_session(uuid, jsonb, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_correction_request(uuid, text, text) TO authenticated;
