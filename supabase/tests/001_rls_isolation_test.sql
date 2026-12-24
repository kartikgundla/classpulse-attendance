-- ClassPulse Database Integrity & RLS Isolation Verification Script (Phase 2)
-- Run inside a transaction against a local Supabase PostgreSQL instance after migrations:
--   psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/001_rls_isolation_test.sql
-- Everything runs inside BEGIN ... ROLLBACK so no test records persist.

BEGIN;

DO $$
DECLARE
    v_cr_a uuid := gen_random_uuid();
    v_cr_b uuid := gen_random_uuid();
    v_stu_a1_user uuid := gen_random_uuid();
    v_stu_a2_user uuid := gen_random_uuid();
    v_class_a uuid;
    v_class_b uuid;
    v_sub_a uuid;
    v_sub_b uuid;
    v_batch_a1 uuid;
    v_batch_a2 uuid;
    v_stu_a1 uuid;
    v_stu_a2 uuid;
    v_stu_b1 uuid;
    v_sess_draft uuid;
    v_sess_submitted uuid;
    v_visible_count integer;
    v_failed boolean;
BEGIN
    -- Seed auth users (requires postgres/supabase_admin role on local DB)
    INSERT INTO auth.users (id, email) VALUES
        (v_cr_a, 'cr_a@test.invalid'),
        (v_cr_b, 'cr_b@test.invalid'),
        (v_stu_a1_user, 'stu_a1@test.invalid'),
        (v_stu_a2_user, 'stu_a2@test.invalid');

    -- Create Class A and Class B
    INSERT INTO public.classes (institution_name, name, department, academic_year, semester, created_by)
    VALUES ('Test Inst', 'Class A', 'Comp', '2026-27', 'Sem 5', v_cr_a)
    RETURNING id INTO v_class_a;

    INSERT INTO public.classes (institution_name, name, department, academic_year, semester, created_by)
    VALUES ('Test Inst', 'Class B', 'Comp', '2026-27', 'Sem 5', v_cr_b)
    RETURNING id INTO v_class_b;

    INSERT INTO public.class_memberships (class_id, user_id, role, can_take_attendance, can_export_reports, can_manage_students) VALUES
        (v_class_a, v_cr_a, 'primary_cr', true, true, true),
        (v_class_b, v_cr_b, 'primary_cr', true, true, true),
        (v_class_a, v_stu_a1_user, 'student', false, false, false),
        (v_class_a, v_stu_a2_user, 'student', false, false, false);

    -- 1. Roll numbers unique per class, allowed across different classes
    INSERT INTO public.students (class_id, user_id, roll_number, full_name)
    VALUES (v_class_a, v_stu_a1_user, '01', 'Student A1') RETURNING id INTO v_stu_a1;
    INSERT INTO public.students (class_id, user_id, roll_number, full_name)
    VALUES (v_class_a, v_stu_a2_user, '02', 'Student A2') RETURNING id INTO v_stu_a2;
    INSERT INTO public.students (class_id, roll_number, full_name)
    VALUES (v_class_b, '01', 'Student B1') RETURNING id INTO v_stu_b1;

    -- Duplicate roll number in same class must fail
    v_failed := false;
    BEGIN
        INSERT INTO public.students (class_id, roll_number, full_name) VALUES (v_class_a, '01', 'Dup');
    EXCEPTION WHEN unique_violation THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'Expected unique_violation for duplicate roll number in class'; END IF;

    -- Subjects & batches
    INSERT INTO public.subjects (class_id, name, code, has_lectures, has_practicals)
    VALUES (v_class_a, 'Sub A', 'SA1', true, true) RETURNING id INTO v_sub_a;
    INSERT INTO public.subjects (class_id, name, code, has_lectures, has_practicals)
    VALUES (v_class_b, 'Sub B', 'SB1', true, false) RETURNING id INTO v_sub_b;

    INSERT INTO public.practical_batches (class_id, code, name)
    VALUES (v_class_a, 'B1', 'Batch 1') RETURNING id INTO v_batch_a1;
    INSERT INTO public.practical_batches (class_id, code, name)
    VALUES (v_class_a, 'B2', 'Batch 2') RETURNING id INTO v_batch_a2;

    -- Cross-class batch membership must fail
    v_failed := false;
    BEGIN
        INSERT INTO public.batch_memberships (batch_id, student_id) VALUES (v_batch_a1, v_stu_b1);
    EXCEPTION WHEN raise_exception THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'Expected error for cross-class batch membership'; END IF;

    INSERT INTO public.batch_memberships (batch_id, student_id) VALUES (v_batch_a1, v_stu_a1);
    INSERT INTO public.batch_memberships (batch_id, student_id) VALUES (v_batch_a2, v_stu_a2);

    -- 2. Practical session without batch_id must fail
    v_failed := false;
    BEGIN
        INSERT INTO public.attendance_sessions (class_id, subject_id, session_type, session_date, period_label, created_by)
        VALUES (v_class_a, v_sub_a, 'practical', CURRENT_DATE, 'P1', v_cr_a);
    EXCEPTION WHEN check_violation THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'Expected check_violation for practical session without batch_id'; END IF;

    -- Draft & Submitted lecture sessions
    INSERT INTO public.attendance_sessions (class_id, subject_id, session_type, session_date, period_label, status, created_by)
    VALUES (v_class_a, v_sub_a, 'lecture', CURRENT_DATE, 'P1', 'draft', v_cr_a) RETURNING id INTO v_sess_draft;
    INSERT INTO public.attendance_sessions (class_id, subject_id, session_type, session_date, period_label, status, created_by)
    VALUES (v_class_a, v_sub_a, 'lecture', CURRENT_DATE, 'P2', 'submitted', v_cr_a) RETURNING id INTO v_sess_submitted;

    -- Duplicate active session must fail
    v_failed := false;
    BEGIN
        INSERT INTO public.attendance_sessions (class_id, subject_id, session_type, session_date, period_label, status, created_by)
        VALUES (v_class_a, v_sub_a, 'lecture', CURRENT_DATE, 'P2', 'draft', v_cr_a);
    EXCEPTION WHEN unique_violation THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'Expected unique_violation for duplicate session'; END IF;

    -- Attendance records
    INSERT INTO public.attendance_records (session_id, student_id, status, marked_by) VALUES
        (v_sess_draft, v_stu_a1, 'present', v_cr_a),
        (v_sess_submitted, v_stu_a1, 'present', v_cr_a),
        (v_sess_submitted, v_stu_a2, 'absent', v_cr_a);

    -- 3. Audit log immutability
    INSERT INTO public.audit_logs (class_id, actor_id, action, entity_type, entity_id)
    VALUES (v_class_a, v_cr_a, 'test.event', 'class', v_class_a);
    v_failed := false;
    BEGIN
        UPDATE public.audit_logs SET action = 'tampered' WHERE class_id = v_class_a;
    EXCEPTION WHEN raise_exception THEN
        v_failed := true;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'Expected audit_logs UPDATE to fail'; END IF;

    -- 4. RLS tests as Student A1
    PERFORM set_config('request.jwt.claims', json_build_object('sub', v_stu_a1_user, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;

    SELECT count(*) INTO v_visible_count FROM public.students;
    IF v_visible_count <> 1 THEN
        RAISE EXCEPTION 'RLS failure: Student A1 expected 1 student row, got %', v_visible_count;
    END IF;

    SELECT count(*) INTO v_visible_count FROM public.attendance_records;
    IF v_visible_count <> 1 THEN
        RAISE EXCEPTION 'RLS failure: Student A1 expected 1 submitted attendance row, got %', v_visible_count;
    END IF;

    -- Student A1 must not be able to update attendance_records
    UPDATE public.attendance_records SET status = 'present' WHERE student_id = v_stu_a1;
    GET DIAGNOSTICS v_visible_count = ROW_COUNT;
    IF v_visible_count <> 0 THEN
        RAISE EXCEPTION 'RLS failure: Student A1 modified % attendance rows', v_visible_count;
    END IF;

    -- 5. RLS tests as CR A (must not see Class B)
    RESET ROLE;
    PERFORM set_config('request.jwt.claims', json_build_object('sub', v_cr_a, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;

    SELECT count(*) INTO v_visible_count FROM public.classes WHERE id = v_class_b;
    IF v_visible_count <> 0 THEN
        RAISE EXCEPTION 'RLS failure: CR A could see Class B';
    END IF;

    RESET ROLE;
    RAISE NOTICE 'All Phase 2 schema integrity and RLS isolation checks PASSED.';
END $$;

ROLLBACK;
