-- 0338 (29 Nov 2026, D144): retention of removed items and history.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
-- Owner decisions: a removed item is restorable for 30 days, then cleared for
-- good with its children, version history and files; either partner restores a
-- removed shared item; history of kept items is trimmed after 1 year but the
-- latest 5 versions of every item are always kept (yearly events and items
-- changed rarely keep their history). Finances are not touched (archive is
-- not removal; payments are permanent, D118). Deleted accounts keep their own
-- finalizer.
--
-- Pieces:
-- 1. private.retention_file_queue: files of cleared rows, removed through the
--    Storage API by the worker `onespace-retention-file-purge` (never by
--    deleting storage.objects rows, which would orphan the bytes).
-- 2. private.retention_purge(p_dry_run): nightly. Queues the files, then
--    deletes each removed row older than 30 days one at a time; a row that
--    something still needs (a restricting reference) is skipped, never forced.
--    p_dry_run = true counts without deleting.
-- 3. History trim: revisions and change-log entries older than 1 year, except
--    the latest 5 per item; change-log entries of items that no longer exist
--    go after 1 year.
-- 4. restore_shared_reminder(): a removed shared reminder can be restored by
--    either partner (editing stays with its creator).
-- 5. Two scheduled jobs: the purge at 03:47 UTC; the file worker every 30
--    minutes, called only when files are waiting.

-- ---------------------------------------------------------------- 1. file queue
create table if not exists private.retention_file_queue (
  bucket_id text not null,
  object_path text not null,
  queued_at timestamptz not null default now(),
  deleted_at timestamptz,
  lease_id uuid,
  leased_at timestamptz,
  attempts integer not null default 0,
  last_error text,
  primary key (bucket_id, object_path)
);
alter table private.retention_file_queue enable row level security;
revoke all on private.retention_file_queue from public, anon, authenticated;
create index if not exists retention_file_queue_open_idx on private.retention_file_queue (queued_at) where deleted_at is null;

create or replace function private.retention_queue_file(p_bucket text, p_path text)
returns void language sql security definer set search_path = '' as $$
  insert into private.retention_file_queue(bucket_id, object_path)
  select p_bucket, p_path where p_bucket like 'onespace-%' and coalesce(p_path, '') <> ''
  on conflict (bucket_id, object_path) do nothing;
$$;
revoke all on function private.retention_queue_file(text, text) from public, anon, authenticated;

-- True while any row still points at the file (then it must stay).
create or replace function private.retention_file_in_use(p_bucket text, p_path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.memory_photos m where m.storage_bucket_id = p_bucket and m.object_path = p_path)
      or exists (select 1 from public.note_images n where n.storage_bucket_id = p_bucket and n.object_path = p_path)
      or exists (select 1 from public.trip_attachments t where t.storage_bucket_id = p_bucket and t.object_path = p_path)
      or exists (select 1 from public.items_to_sort i where i.file_bucket_id = p_bucket and i.file_path = p_path)
      or exists (select 1 from public.activity_components c where c.payload->>'bucket_id' = p_bucket and c.payload->>'object_path' = p_path)
      or exists (select 1 from public.activity_comments x where x.voice_bucket_id = p_bucket and x.voice_path = p_path);
$$;
revoke all on function private.retention_file_in_use(text, text) from public, anon, authenticated;

-- Worker lease: up to 20 files no row uses any more.
create or replace function public.retention_claim_files(p_limit integer default 20)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  if current_user <> 'service_role' and auth.role() is distinct from 'service_role' then
    raise exception 'Service-only file cleanup' using errcode = '42501';
  end if;
  with eligible as (
    select q.bucket_id, q.object_path from private.retention_file_queue q
     where q.deleted_at is null and q.attempts < 10
       and (q.leased_at is null or q.leased_at < now() - interval '5 minutes')
       and not private.retention_file_in_use(q.bucket_id, q.object_path)
     order by q.queued_at
     for update of q skip locked
     limit least(greatest(coalesce(p_limit, 20), 1), 50)
  ), leased as (
    update private.retention_file_queue q set lease_id = gen_random_uuid(), leased_at = now(), attempts = q.attempts + 1
      from eligible e where q.bucket_id = e.bucket_id and q.object_path = e.object_path
    returning q.bucket_id, q.object_path, q.lease_id
  )
  select coalesce(jsonb_agg(jsonb_build_object('bucket_id', bucket_id, 'object_path', object_path, 'lease_id', lease_id)), '[]'::jsonb)
    into result from leased;
  return result;
end $$;
revoke all on function public.retention_claim_files(integer) from public, anon, authenticated;
grant execute on function public.retention_claim_files(integer) to service_role;

create or replace function public.retention_ack_file(p_bucket_id text, p_object_path text, p_lease_id uuid, p_succeeded boolean, p_error text default null)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if current_user <> 'service_role' and auth.role() is distinct from 'service_role' then
    raise exception 'Service-only file cleanup' using errcode = '42501';
  end if;
  update private.retention_file_queue set
      deleted_at = case when p_succeeded then now() else null end,
      lease_id = null, leased_at = null,
      last_error = case when p_succeeded then null else left(coalesce(p_error, 'failed'), 300) end
   where bucket_id = p_bucket_id and object_path = p_object_path and lease_id = p_lease_id;
  return found;
end $$;
revoke all on function public.retention_ack_file(text, text, uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.retention_ack_file(text, text, uuid, boolean, text) to service_role;

-- ---------------------------------------------------------------- 2. the purge
create or replace function private.retention_purge(p_dry_run boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  cutoff timestamptz := now() - interval '30 days';
  history_cutoff timestamptz := now() - interval '1 year';
  t text; r record; n int; deleted int; skipped int; files int := 0;
  report jsonb := '{}'::jsonb;
  -- Children first, then whole items; a parent's delete takes its children
  -- (foreign keys cascade) and its version history with it.
  tables text[] := array[
    'memory_photos','note_images','trip_attachments','trip_items','trip_flight_options','trip_messages',
    'activity_components','task_checklist_items','occasion_plan_steps','occasion_budget_items',
    'shared_experience_comments',
    'activities','goals','items_to_sort','memories','notes','occasion_plans','places','reminders',
    'saved_contacts','shared_experiences','shared_trips','space_counters','space_events','space_special_dates'];
begin
  -- Files of everything that is about to go, including files of children
  -- that go with a removed parent.
  if not p_dry_run then
    for r in
      select m.storage_bucket_id b, m.object_path p from public.memory_photos m
        left join public.memories x on x.id = m.memory_id
       where m.archived_at < cutoff or x.archived_at < cutoff
      union all
      select i.storage_bucket_id, i.object_path from public.note_images i
        left join public.notes x on x.id = i.note_id
       where i.archived_at < cutoff or x.archived_at < cutoff
      union all
      select a.storage_bucket_id, a.object_path from public.trip_attachments a
        left join public.shared_trips x on x.id = a.trip_id
       where a.archived_at < cutoff or x.archived_at < cutoff
      union all
      select s.file_bucket_id, s.file_path from public.items_to_sort s where s.archived_at < cutoff
      union all
      select c.payload->>'bucket_id', c.payload->>'object_path' from public.activity_components c
        left join public.activities x on x.id = c.activity_id
       where c.payload ? 'object_path' and (c.archived_at < cutoff or x.archived_at < cutoff)
      union all
      select v.voice_bucket_id, v.voice_path from public.activity_comments v
        join public.activities x on x.id = v.activity_id
       where v.voice_path is not null and x.archived_at < cutoff
    loop
      perform private.retention_queue_file(r.b, r.p);
      files := files + 1;
    end loop;
  end if;

  foreach t in array tables loop
    deleted := 0; skipped := 0;
    if p_dry_run then
      execute format('select count(*) from public.%I where archived_at < $1', t) into n using cutoff;
      report := report || jsonb_build_object(t, n);
      continue;
    end if;
    for r in execute format('select id from public.%I where archived_at < $1 order by archived_at limit 5000', t) using cutoff loop
      begin
        execute format('delete from public.%I where id = $1', t) using r.id;
        get diagnostics n = row_count;
        deleted := deleted + n;
      exception when foreign_key_violation or restrict_violation then
        skipped := skipped + 1; -- still needed by something else: kept
      end;
    end loop;
    if deleted > 0 or skipped > 0 then
      report := report || jsonb_build_object(t, jsonb_build_object('deleted', deleted, 'kept_in_use', skipped));
    end if;
  end loop;

  -- ---------------------------------------------------------- 3. history
  if not p_dry_run then
    delete from public.activity_revisions v using (
      select id, row_number() over (partition by activity_id order by changed_at desc, id desc) rn from public.activity_revisions) k
     where v.id = k.id and k.rn > 5 and v.changed_at < history_cutoff;
    delete from public.activity_component_revisions v using (
      select id, row_number() over (partition by component_id order by changed_at desc, id desc) rn from public.activity_component_revisions) k
     where v.id = k.id and k.rn > 5 and v.changed_at < history_cutoff;
    delete from public.memory_photo_revisions v using (
      select id, row_number() over (partition by photo_id order by changed_at desc, id desc) rn from public.memory_photo_revisions) k
     where v.id = k.id and k.rn > 5 and v.changed_at < history_cutoff;
    delete from public.occasion_plan_revisions v using (
      select id, row_number() over (partition by record_kind, record_id order by changed_at desc, id desc) rn from public.occasion_plan_revisions) k
     where v.id = k.id and k.rn > 5 and v.changed_at < history_cutoff;
    delete from public.saved_contact_revisions v using (
      select id, row_number() over (partition by contact_id order by changed_at desc, id desc) rn from public.saved_contact_revisions) k
     where v.id = k.id and k.rn > 5 and v.changed_at < history_cutoff;
    delete from public.shared_experience_revisions v using (
      select id, row_number() over (partition by experience_id order by changed_at desc, id desc) rn from public.shared_experience_revisions) k
     where v.id = k.id and k.rn > 5 and v.changed_at < history_cutoff;
    delete from public.trip_revisions v using (
      select id, row_number() over (partition by record_kind, record_id order by changed_at desc, id desc) rn from public.trip_revisions) k
     where v.id = k.id and k.rn > 5 and v.changed_at < history_cutoff;
    -- Change log: the latest 5 entries of a live item stay; entries of an
    -- item that no longer exists go after 1 year (they hold no content).
    delete from public.record_action_history h using (
      select id, row_number() over (partition by record_kind, record_id order by happened_at desc, id desc) rn
        from public.record_action_history) k
     where h.id = k.id and h.happened_at < history_cutoff
       and (k.rn > 5 or not exists (
         select 1 from (values
           ('activity','activities'),('checkin','daily_checkins'),('contact','saved_contacts'),('event','space_events'),
           ('experience','shared_experiences'),('fin_item','fin_items'),('memory','memories'),('note','notes'),
           ('occasion','occasion_plans'),('reminder','reminders'),('task','tasks'),('trip','shared_trips')) m(kind, tbl)
          where m.kind = h.record_kind
            and private.retention_row_exists(m.tbl, h.record_id)));
    get diagnostics n = row_count;
    report := report || jsonb_build_object('change_log_trimmed', n);
  end if;

  return report || jsonb_build_object('files_queued', files, 'dry_run', p_dry_run, 'cutoff', cutoff);
end $$;
revoke all on function private.retention_purge(boolean) from public, anon, authenticated;

create or replace function private.retention_row_exists(p_table text, p_id uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare found_it boolean;
begin
  if p_table not in ('activities','daily_checkins','saved_contacts','space_events','shared_experiences','fin_items',
                     'memories','notes','occasion_plans','reminders','tasks','shared_trips') then
    return true; -- unknown kind: keep its entries
  end if;
  execute format('select exists (select 1 from public.%I where id = $1)', p_table) into found_it using p_id;
  return found_it;
end $$;
revoke all on function private.retention_row_exists(text, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------- 4. either partner restores a shared reminder
create or replace function public.restore_shared_reminder(p_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Sign in first' using errcode = '42501'; end if;
  update public.reminders r set archived_at = null
   where r.id = p_id and r.archived_at is not null
     and r.archived_at >= now() - interval '30 days'
     and (r.created_by = me
          or (r.visibility = 'shared' and r.space_id is not null and private.is_space_member(r.space_id)));
  return found;
end $$;
revoke all on function public.restore_shared_reminder(uuid) from public, anon;
grant execute on function public.restore_shared_reminder(uuid) to authenticated;

-- ---------------------------------------------------------------- 5. schedule
select cron.unschedule(jobid) from cron.job where jobname in ('onespace-retention-purge', 'onespace-retention-file-purge');
select cron.schedule('onespace-retention-purge', '47 3 * * *', $$select private.retention_purge(false)$$);
select cron.schedule('onespace-retention-file-purge', '17,47 * * * *', $c$
  select net.http_post(
    url := 'https://ugwrpeduzyzrujkizqfo.supabase.co/functions/v1/onespace-retention-file-purge',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-onespace-qa-media-purge-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'onespace_qa_media_purge_secret' limit 1)),
    body := '{}'::jsonb, timeout_milliseconds := 30000)
  where exists (select 1 from private.retention_file_queue q where q.deleted_at is null and q.attempts < 10);
$c$);
