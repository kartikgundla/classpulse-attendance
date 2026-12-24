do $$
declare f record;
begin
    for f in
        select p.oid::regprocedure as sig, p.prosecdef,
               p.prorettype = 'trigger'::regtype as is_trigger
        from pg_proc p
        where p.pronamespace = 'public'::regnamespace
    loop
        execute format('alter function %s set search_path = %L', f.sig, '');
        if f.prosecdef then
            execute format('revoke execute on function %s from public, anon', f.sig);
            if f.is_trigger then
                execute format('revoke execute on function %s from authenticated', f.sig);
            else
                execute format('grant execute on function %s to authenticated', f.sig);
            end if;
        end if;
    end loop;
end;
$$;
