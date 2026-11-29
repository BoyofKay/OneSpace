-- PRODUCTION rollout of 0340 + 0341 + 0342 (29 Nov 2026, D146/D147) — Frankfurt letcgxbnblohhfyeuigz.
-- Apply ONLY after the owner's explicit approval. Out of order on purpose: these three
-- need nothing from 0325-0339 (they use spaces, space_members and functions Production already has).
-- Checked 29 Nov 2026 (read-only): Production's 194 is_space_member policies on 55
-- tables have the same fingerprint as QA's before 0340 (ab9e5ac462da3041d34da7da4b14be93),
-- and its three change-log policies are word for word QA's, so QA's equivalence proof
-- (0 mismatches, 9,011 spaces x 6 accounts) holds. Production's onespace_today has the
-- form 0342 expects (checked). Text below = 0340 + 0341 + 0342 unchanged.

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

alter policy "Read history only through readable current records" on public.record_action_history
  using ((space_id = any ((select private.my_space_ids())::uuid[])) and (
    ((record_kind = 'note') and exists (select 1 from public.notes n
       where n.id = record_action_history.record_id and n.space_id = record_action_history.space_id))
    or ((record_kind = 'task') and exists (select 1 from public.tasks t
       where t.id = record_action_history.record_id and t.space_id = record_action_history.space_id))
    or ((record_kind = 'goal') and exists (select 1 from public.goals g
       where g.id = record_action_history.record_id and g.space_id = record_action_history.space_id))
    or ((record_kind = 'memory') and exists (select 1 from public.memories m
       where m.id = record_action_history.record_id and m.space_id = record_action_history.space_id))
    or ((record_kind = 'event') and exists (select 1 from public.space_events e
       where e.id = record_action_history.record_id and e.space_id = record_action_history.space_id))
    or ((record_kind = 'reminder') and exists (select 1 from public.reminders r
       where r.id = record_action_history.record_id and r.space_id = record_action_history.space_id))
    or ((record_kind = 'occasion') and exists (select 1 from public.occasion_plans p
       where p.id = record_action_history.record_id and p.space_id = record_action_history.space_id))
    or ((record_kind = 'experience') and exists (select 1 from public.shared_experiences x
       where x.id = record_action_history.record_id and x.space_id = record_action_history.space_id))
    or ((record_kind = 'trip') and exists (select 1 from public.shared_trips t
       where t.id = record_action_history.record_id and t.space_id = record_action_history.space_id))
    or ((record_kind = 'contact') and exists (select 1 from public.saved_contacts c
       where c.id = record_action_history.record_id and c.space_id = record_action_history.space_id))
    or ((record_kind = 'checkin') and exists (select 1 from public.daily_checkins d
       where d.id = record_action_history.record_id and d.space_id = record_action_history.space_id))
    or ((record_kind = 'checkin_request') and exists (select 1 from public.partner_checkin_requests q
       where q.id = record_action_history.record_id and q.space_id = record_action_history.space_id))));

alter policy "Read history of visible activities" on public.record_action_history
  using ((space_id = any ((select private.my_space_ids())::uuid[])) and (record_kind = 'activity')
    and exists (select 1 from public.activities a
      where a.id = record_action_history.record_id and a.space_id = record_action_history.space_id));

alter policy "Read history of visible experience comments" on public.record_action_history
  using ((space_id = any ((select private.my_space_ids())::uuid[])) and (record_kind = 'experience_comment')
    and exists (select 1 from public.shared_experience_comments c
      join public.shared_experiences x on x.id = c.experience_id
      where c.id = record_action_history.record_id and x.space_id = record_action_history.space_id));

-- The list's change log filters by kind and newest first.
create index if not exists record_action_history_space_kind_time_idx
  on public.record_action_history (space_id, record_kind, happened_at desc);

do $today$
declare def text;
begin
  def := pg_get_functiondef('public.onespace_today(date)'::regprocedure);
  if position('get_home_snapshot_v2(p_today) as snap offset 0) s' in def) > 0 then
    raise notice '0342: already applied';
    return;
  end if;
  if position('get_home_snapshot_v2(p_today) as snap) s' in def) = 0 then
    raise exception '0342: onespace_today has an unexpected form; not changed';
  end if;
  execute replace(def, 'get_home_snapshot_v2(p_today) as snap) s',
                       'get_home_snapshot_v2(p_today) as snap offset 0) s');
end $today$;
