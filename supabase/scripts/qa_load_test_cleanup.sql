-- QA LOAD TEST CLEANUP (29 Nov 2026, D146). QA ONLY: ugwrpeduzyzrujkizqfo.
-- Removes every row that belongs to a made-up load-test account or couple
-- (private.loadtest_users / private.loadtest_spaces), then the tracking tables
-- and the seed function. Real accounts are never touched: every delete is
-- keyed on the tracked ids only.
--
-- Usage: set local session_replication_role = replica; select private.loadtest_cleanup();
--        (one call; repeat until it returns 0)
--        then the final block at the bottom.

create or replace function private.loadtest_cleanup(p_limit int default 400)
returns bigint language plpgsql set search_path = '' as $$
declare col record; total bigint := 0; k bigint; uids uuid[]; sids uuid[];
begin
  select coalesce(array_agg(user_id), '{}') into uids
    from (select user_id from private.loadtest_users order by couple_no, side limit p_limit * 2) x;
  select coalesce(array_agg(s.space_id), '{}') into sids
    from private.loadtest_spaces s
   where s.couple_no in (select couple_no from private.loadtest_users where user_id = any(uids));
  -- personal spaces of these accounts
  sids := sids || coalesce((select array_agg(id) from public.spaces where personal_owner = any(uids)), '{}');
  if cardinality(uids) = 0 then return 0; end if;

  if current_setting('session_replication_role') <> 'replica' then
    raise exception 'Run SET LOCAL session_replication_role = replica first';
  end if;
  -- Every uuid column in public/private that points at a person or a space.
  for col in
    select c.table_schema s, c.table_name t, c.column_name cname,
           case when c.column_name in ('space_id') or (fk.ref = 'spaces') then 'space' else 'user' end what
      from information_schema.columns c
      join information_schema.tables tb on tb.table_schema = c.table_schema and tb.table_name = c.table_name
                                        and tb.table_type = 'BASE TABLE'
      left join lateral (
        select cf.relname ref from pg_constraint k
          join pg_class cf on cf.oid = k.confrelid
          join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
         where k.contype = 'f' and k.conrelid = format('%I.%I', c.table_schema, c.table_name)::regclass
           and a.attname = c.column_name and cardinality(k.conkey) = 1 limit 1) fk on true
     where c.table_schema in ('public', 'private') and c.udt_name = 'uuid'
       and c.table_name not in ('loadtest_users', 'loadtest_spaces')
       and (fk.ref in ('users', 'profiles', 'spaces', 'user_private_spaces')
            or c.column_name in ('space_id', 'private_space_id', 'created_by', 'user_id', 'owner_id',
                                 'recipient_id', 'actor_id'))
  loop
    execute format('delete from %I.%I where %I = any($1)', col.s, col.t, col.cname)
      using case when col.what = 'space' then sids else uids end;
    get diagnostics k = row_count; total := total + k;
  end loop;
  -- Child rows keyed only by their parent (no person column).
  delete from public.reminder_recipients r where not exists (select 1 from public.reminders x where x.id = r.reminder_id);
  get diagnostics k = row_count; total := total + k;
  delete from public.fin_payments p where not exists (select 1 from public.fin_items x where x.id = p.item_id);
  get diagnostics k = row_count; total := total + k;
  delete from public.spaces where id = any(sids);
  get diagnostics k = row_count; total := total + k;
  delete from public.profiles where id = any(uids);
  delete from auth.identities where user_id = any(uids);
  delete from auth.sessions where user_id = any(uids);
  delete from auth.users where id = any(uids);
  get diagnostics k = row_count; total := total + k;

  delete from private.loadtest_spaces where space_id = any(sids);
  delete from private.loadtest_users where user_id = any(uids);
  return total;
end $$;
revoke all on function private.loadtest_cleanup(int) from public, anon, authenticated;

-- Final block (after loadtest_cleanup() returns 0):
-- select count(*) from auth.users where email like 'loadtest+%@onespace.invalid';  -- must be 0
-- select count(*) from public.spaces where name like 'Load test %';                 -- must be 0
-- drop function private.loadtest_seed(int, int);
-- drop function private.loadtest_seed_content(int, int);
-- drop function private.loadtest_cleanup(int);
-- drop table private.loadtest_users, private.loadtest_spaces;
-- vacuum analyze;
