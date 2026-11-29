-- 0340 (29 Nov 2026, D146): scale — row security that uses indexes.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- Load test on QA (3,000 made-up couples, ~2 million rows): screens that rely
-- on row security alone became slow for EVERY user, even one with little data,
-- because 194 policies on 55 tables called private.is_space_member(space_id)
-- once per row of the whole table (reminders list 3.5 s, Plans 4.3 s, Notes
-- 2.2 s, search 25.7 s, Today 4.3 s).
--
-- 1. private.my_space_ids(): the caller's spaces (couple space + personal
--    space), the same set is_space_member() checks against.
-- 2. Every public policy's "private.is_space_member(X)" becomes
--    "(X = any ((select private.my_space_ids())::uuid[]))". The list is worked
--    out once per query and the space_id index is used. Same people see the same
--    rows: every use is a plain positive condition (no NOT / CASE / comparison),
--    where "no" and "unknown" both hide the row.
-- 3. Indexes on coalesce(space_id, private_space_id) for the three tables Today
--    joins that way (calendar events, reminders, to-dos).

-- ---------------------------------------------------------------- 1
create or replace function private.my_space_ids()
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array(
    select m.space_id from public.space_members m where m.user_id = (select auth.uid())
    union
    select s.id from public.spaces s where s.personal_owner = (select auth.uid())), '{}')
$$;
revoke all on function private.my_space_ids() from public, anon;
grant execute on function private.my_space_ids() to authenticated, service_role;

-- ---------------------------------------------------------------- 2
do $rls$
declare p record; q text; c text; n int := 0;
  pat constant text := 'private\.is_space_member\((([a-z_]+\.)?[a-z_]+)\)';
  rep constant text := '(\1 = any ((select private.my_space_ids())::uuid[]))';
begin
  for p in
    select schemaname, tablename, policyname, qual, with_check from pg_policies
     where schemaname = 'public'
       and (qual like '%private.is_space_member(%' or with_check like '%private.is_space_member(%')
  loop
    q := regexp_replace(p.qual, pat, rep, 'g');
    c := regexp_replace(p.with_check, pat, rep, 'g');
    if coalesce(q, '') like '%is_space_member(%' or coalesce(c, '') like '%is_space_member(%' then
      raise exception 'Unexpected policy form on %.%: %', p.tablename, p.policyname, coalesce(q, c);
    end if;
    execute format('alter policy %I on %I.%I', p.policyname, p.schemaname, p.tablename)
      || case when q is not null then format(' using (%s)', q) else '' end
      || case when c is not null then format(' with check (%s)', c) else '' end;
    n := n + 1;
  end loop;
  raise notice '0340: % policies rewritten', n;
end $rls$;

-- ---------------------------------------------------------------- 3
create index if not exists space_events_any_space_idx on public.space_events ((coalesce(space_id, private_space_id)));
create index if not exists reminders_any_space_idx on public.reminders ((coalesce(space_id, private_space_id)));
create index if not exists tasks_any_space_idx on public.tasks ((coalesce(space_id, private_space_id)));
