create or replace function public.audit_session_status()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    if new.status in ('locked', 'cancelled')
       or (new.status = 'open' and old.status in ('submitted', 'locked')) then
        insert into public.audit_logs
            (class_id, actor_id, action, entity_type, entity_id, old_values, new_values)
        values (new.class_id, auth.uid(),
            'attendance.' || case new.status when 'open' then 'reopened' else new.status end,
            'attendance_session', new.id,
            jsonb_build_object('status', old.status), jsonb_build_object('status', new.status));
    end if;
    return new;
end;
$$;

create trigger trg_audit_session_status
    after update of status on public.attendance_sessions
    for each row when (old.status is distinct from new.status)
    execute function public.audit_session_status();
