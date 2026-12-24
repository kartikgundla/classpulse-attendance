-- ClassPulse — Fictional Seed Template (Phase 2)
-- IMPORTANT: Contains fictional demo placeholders ONLY.
-- Never place real student names, emails, enrollment numbers, or credentials here.
--
-- How to use locally (after running `supabase db push` or `supabase db reset`):
-- 1. Create test auth users in Supabase Studio (or via Auth API):
--      - CR user      -> replace :cr_user_id
--      - Student A    -> replace :student_a_user_id
--      - Student B    -> replace :student_b_user_id
-- 2. Execute this script with real test UUIDs in a local/staging database only.

/*
DO $$
DECLARE
    v_cr_user uuid := '00000000-0000-0000-0000-000000000001';
    v_student_a_user uuid := '00000000-0000-0000-0000-000000000002';
    v_student_b_user uuid := '00000000-0000-0000-0000-000000000003';
    v_inst_id uuid := gen_random_uuid();
    v_class_id uuid := gen_random_uuid();
    v_sub_dsa uuid := gen_random_uuid();
    v_batch_b1 uuid := gen_random_uuid();
    v_batch_b2 uuid := gen_random_uuid();
    v_stu_1 uuid := gen_random_uuid();
    v_stu_2 uuid := gen_random_uuid();
BEGIN
    INSERT INTO public.institutions (id, name, code, timezone)
    VALUES (v_inst_id, 'Example Polytechnic Institute', 'EPI', 'Asia/Kolkata');

    INSERT INTO public.classes (
        id, institution_id, institution_name, name, department,
        academic_year, semester, division, attendance_threshold, timezone, created_by
    )
    VALUES (
        v_class_id, v_inst_id, 'Example Polytechnic Institute', 'Demo Computer Engineering',
        'Computer Engineering', '2026-27', 'Sem 5', 'A', 75.00, 'Asia/Kolkata', v_cr_user
    );

    INSERT INTO public.attendance_policies (class_id, late_credit, excused_policy)
    VALUES (v_class_id, 1.00, 'exclude');

    INSERT INTO public.class_memberships (class_id, user_id, role, can_take_attendance, can_export_reports, can_manage_students)
    VALUES
        (v_class_id, v_cr_user, 'primary_cr', true, true, true),
        (v_class_id, v_student_a_user, 'student', false, false, false),
        (v_class_id, v_student_b_user, 'student', false, false, false);

    INSERT INTO public.students (id, class_id, user_id, roll_number, full_name, email)
    VALUES
        (v_stu_1, v_class_id, v_student_a_user, '01', 'Aarav Demo', 'aarav.demo@example.invalid'),
        (v_stu_2, v_class_id, v_student_b_user, '02', 'Meera Demo', 'meera.demo@example.invalid');

    INSERT INTO public.subjects (id, class_id, name, code, has_lectures, has_practicals)
    VALUES (v_sub_dsa, v_class_id, 'Data Structures', 'DS101', true, true);

    INSERT INTO public.practical_batches (id, class_id, code, name)
    VALUES
        (v_batch_b1, v_class_id, 'B1', 'Batch 1'),
        (v_batch_b2, v_class_id, 'B2', 'Batch 2');

    INSERT INTO public.batch_memberships (batch_id, student_id)
    VALUES
        (v_batch_b1, v_stu_1),
        (v_batch_b2, v_stu_2);
END $$;
*/
