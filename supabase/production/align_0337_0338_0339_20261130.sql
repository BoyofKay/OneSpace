-- PRODUCTION rollout of 0337 + 0338 + 0339 part 1 (30 Nov 2026, D142/D144/D145/D152) — Frankfurt letcgxbnblohhfyeuigz.
-- Apply ONLY after the owner's explicit approval. Brings Production level with QA
-- (Finances retired, D152, so every Finances line is left out):
--   0337 job-history cleanup, workers called only with work, foreign-key indexes,
--        row security evaluated once, Command Center key check, one search call;
--   0338 retention of removed items (30 days) and history (1 year, latest 5 kept),
--        partner restores a shared reminder; needs the edge function
--        onespace-retention-file-purge deployed to Production first;
--   0339 part 1 cached time-zone names (part 2, fin_snapshot, is Finances: left out).
-- Text = the QA files with: QA URL -> Production URL; fin_ index lines removed;
-- ('fin_item','fin_items') and 'fin_items' removed from the retention functions
-- (as 0344 did on QA).
-- Checked 30 Nov 2026 (read-only): Production has the same job names, Vault secret
-- names and queue tables as QA; none of search_everything, retention_purge,
-- time_zone_names exist yet; no fin_ tables.

-- ================================================================ 0337
--
-- 1. Scheduled-job history (cron.job_run_details) was 40% of the database and
--    grew without limit: keep 14 days, cleared nightly.
-- 2. The push worker was called every minute and the two media-purge workers
--    every five minutes even with nothing to do (about 2,000 edge-function
--    calls a day). They are now called only when work is waiting.
-- 3. Every foreign key has an index (121 were missing; deletes of an account
--    or a space scanned whole tables).
--    Storage reads of shared-in files look up items_to_sort.file_path.
-- 4. Four row-security rules evaluated auth.uid()/current_setting() per row.
-- 5. The Command Center status function held a database connection for half
--    a second on every wrong key (60 connections on QA: a few dozen calls a
--    second could exhaust them). It now refuses at once; the key stays long
--    and random, so guessing is not the protection.
-- 6. Search: one call (search_everything) instead of 21 separate requests per
--    search. It runs as the caller, so row security decides what it sees,
--    exactly as before. Matching stays "contains" (ILIKE) inside the caller's
--    own and shared records: per-couple data is small, so a trigram or
--    full-text index would cost storage and write time without speeding it up.

-- ---------------------------------------------------------------- 1. job history
delete from cron.job_run_details where end_time < now() - interval '14 days';
select cron.unschedule(jobid) from cron.job where jobname = 'onespace-cron-history-cleanup';
select cron.schedule('onespace-cron-history-cleanup', '37 3 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '14 days'$$);

-- ---------------------------------------------------------------- 2. call workers only with work
create index if not exists push_outbox_due_idx on private.push_outbox (next_attempt_at)
  where state in ('pending', 'leased');

select cron.alter_job((select jobid from cron.job where jobname = 'onespace-fcm-push-delivery'), command := $c$
  select net.http_post(
    url := 'https://letcgxbnblohhfyeuigz.supabase.co/functions/v1/onespace-push-delivery',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-onespace-push-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'onespace_push_worker_secret' limit 1)),
    body := '{}'::jsonb, timeout_milliseconds := 15000)
  where exists (select 1 from private.push_outbox o
    where o.state in ('pending', 'leased') and o.next_attempt_at <= now() and o.attempts < 8
      and (o.state = 'pending' or o.lease_until < now()));
$c$);

select cron.alter_job((select jobid from cron.job where jobname = 'onespace-qa-shared-media-purge'), command := $c$
  select net.http_post(
    url := 'https://letcgxbnblohhfyeuigz.supabase.co/functions/v1/onespace-qa-shared-media-purge',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-onespace-qa-media-purge-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'onespace_qa_media_purge_secret' limit 1)),
    body := '{}'::jsonb, timeout_milliseconds := 30000)
  where exists (select 1 from public.qa_shared_media_purge_queue q where q.deleted_at is null);
$c$);

select cron.alter_job((select jobid from cron.job where jobname = 'onespace-qa-account-private-media-purge'), command := $c$
  select net.http_post(
    url := 'https://letcgxbnblohhfyeuigz.supabase.co/functions/v1/onespace-qa-account-private-media-purge',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-onespace-qa-account-purge-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'onespace_qa_account_purge_secret' limit 1)),
    body := '{}'::jsonb, timeout_milliseconds := 30000)
  where exists (select 1 from public.qa_account_private_media_purge_queue q where q.deleted_at is null);
$c$);

-- ---------------------------------------------------------------- 3. indexes
create index if not exists items_to_sort_file_path_idx on public.items_to_sort (file_path) where file_path is not null;
create index if not exists push_outbox_device_record_id_fkx on private.push_outbox (device_record_id);
create index if not exists qa_vault_subset_staging_source_space_id_fkx on private.qa_vault_subset_staging (source_space_id);
create index if not exists activities_created_by_fkx on public.activities (created_by);
create index if not exists activities_for_user_id_fkx on public.activities (for_user_id);
create index if not exists activity_attention_snoozes_activity_id_component_id_fkx on public.activity_attention_snoozes (activity_id, component_id);
create index if not exists activity_comments_activity_id_component_id_fkx on public.activity_comments (activity_id, component_id);
create index if not exists activity_comments_activity_id_reply_to_fkx on public.activity_comments (activity_id, reply_to);
create index if not exists activity_comments_author_id_fkx on public.activity_comments (author_id);
create index if not exists activity_component_reactions_activity_id_component_id_fkx on public.activity_component_reactions (activity_id, component_id);
create index if not exists activity_component_reactions_user_id_fkx on public.activity_component_reactions (user_id);
create index if not exists activity_component_revisions_activity_id_component_id_fkx on public.activity_component_revisions (activity_id, component_id);
create index if not exists activity_component_revisions_changed_by_fkx on public.activity_component_revisions (changed_by);
create index if not exists activity_components_created_by_fkx on public.activity_components (created_by);
create index if not exists activity_decisions_activity_id_component_id_fkx on public.activity_decisions (activity_id, component_id);
create index if not exists activity_decisions_created_by_fkx on public.activity_decisions (created_by);
create index if not exists activity_revisions_changed_by_fkx on public.activity_revisions (changed_by);
create index if not exists calendar_partner_reminders_recipient_id_fkx on public.calendar_partner_reminders (recipient_id);
create index if not exists calendar_partner_reminders_sender_id_fkx on public.calendar_partner_reminders (sender_id);
create index if not exists client_errors_user_id_fkx on public.client_errors (user_id);
create index if not exists counter_timeline_members_added_by_fkx on public.counter_timeline_members (added_by);
create index if not exists counter_timelines_created_by_fkx on public.counter_timelines (created_by);
create index if not exists couple_letter_reads_reader_id_fkx on public.couple_letter_reads (reader_id);
create index if not exists couple_letters_space_id_reply_to_fkx on public.couple_letters (space_id, reply_to);
create index if not exists gesture_message_overrides_space_id_fkx on public.gesture_message_overrides (space_id);
create index if not exists gesture_schedules_recipient_id_fkx on public.gesture_schedules (recipient_id);
create index if not exists gesture_schedules_space_id_fkx on public.gesture_schedules (space_id);
create index if not exists gesture_templates_recipient_id_fkx on public.gesture_templates (recipient_id);
create index if not exists gesture_templates_space_id_fkx on public.gesture_templates (space_id);
create index if not exists goals_created_by_fkx on public.goals (created_by);
create index if not exists item_links_created_by_fkx on public.item_links (created_by);
create index if not exists item_links_space_id_fkx on public.item_links (space_id);
create index if not exists memory_photo_revisions_changed_by_fkx on public.memory_photo_revisions (changed_by);
create index if not exists memory_photo_revisions_photo_id_fkx on public.memory_photo_revisions (photo_id);
create index if not exists memory_photos_created_by_fkx on public.memory_photos (created_by);
create index if not exists note_images_created_by_fkx on public.note_images (created_by);
create index if not exists note_references_created_by_fkx on public.note_references (created_by);
create index if not exists notes_created_by_fkx on public.notes (created_by);
create index if not exists object_shares_shared_by_fkx on public.object_shares (shared_by);
create index if not exists object_shares_space_id_fkx on public.object_shares (space_id);
create index if not exists occasion_budget_items_created_by_fkx on public.occasion_budget_items (created_by);
create index if not exists occasion_budget_items_source_activity_id_fkx on public.occasion_budget_items (source_activity_id);
create index if not exists occasion_budget_items_source_component_id_fkx on public.occasion_budget_items (source_component_id);
create index if not exists occasion_budget_log_actor_id_fkx on public.occasion_budget_log (actor_id);
create index if not exists occasion_budget_log_item_id_fkx on public.occasion_budget_log (item_id);
create index if not exists occasion_plan_revisions_changed_by_fkx on public.occasion_plan_revisions (changed_by);
create index if not exists occasion_plan_steps_created_by_fkx on public.occasion_plan_steps (created_by);
create index if not exists occasion_plans_created_by_fkx on public.occasion_plans (created_by);
create index if not exists occasion_proposals_created_by_fkx on public.occasion_proposals (created_by);
create index if not exists partner_checkin_requests_sender_id_fkx on public.partner_checkin_requests (sender_id);
create index if not exists partner_gestures_recipient_id_fkx on public.partner_gestures (recipient_id);
create index if not exists partner_gestures_sender_id_fkx on public.partner_gestures (sender_id);
create index if not exists place_visits_created_by_fkx on public.place_visits (created_by);
create index if not exists place_visits_memory_id_fkx on public.place_visits (memory_id);
create index if not exists place_visits_space_id_fkx on public.place_visits (space_id);
create index if not exists places_created_by_fkx on public.places (created_by);
create index if not exists places_planned_trip_id_fkx on public.places (planned_trip_id);
create index if not exists qa_archive_job_progress_original_space_id_fkx on public.qa_archive_job_progress (original_space_id);
create index if not exists qa_archive_job_progress_recipient_id_fkx on public.qa_archive_job_progress (recipient_id);
create index if not exists record_action_history_actor_id_fkx on public.record_action_history (actor_id);
create index if not exists record_action_history_space_id_fkx on public.record_action_history (space_id);
create index if not exists reminder_actions_actor_id_fkx on public.reminder_actions (actor_id);
create index if not exists reminder_actions_recipient_id_fkx on public.reminder_actions (recipient_id);
create index if not exists saved_contact_revisions_changed_by_fkx on public.saved_contact_revisions (changed_by);
create index if not exists saved_contacts_created_by_fkx on public.saved_contacts (created_by);
create index if not exists scrapbook_invites_invited_by_fkx on public.scrapbook_invites (invited_by);
create index if not exists scrapbook_pages_created_by_fkx on public.scrapbook_pages (created_by);
create index if not exists scrapbook_pages_photo_1_id_fkx on public.scrapbook_pages (photo_1_id);
create index if not exists scrapbook_pages_photo_2_id_fkx on public.scrapbook_pages (photo_2_id);
create index if not exists scrapbook_pages_photo_3_id_fkx on public.scrapbook_pages (photo_3_id);
create index if not exists scrapbook_pages_photo_4_id_fkx on public.scrapbook_pages (photo_4_id);
create index if not exists scrapbook_pages_updated_by_fkx on public.scrapbook_pages (updated_by);
create index if not exists shared_experience_comments_created_by_fkx on public.shared_experience_comments (created_by);
create index if not exists shared_experience_comments_reply_to_fkx on public.shared_experience_comments (reply_to);
create index if not exists shared_experience_reviews_user_id_fkx on public.shared_experience_reviews (user_id);
create index if not exists shared_experience_revisions_changed_by_fkx on public.shared_experience_revisions (changed_by);
create index if not exists shared_experiences_created_by_fkx on public.shared_experiences (created_by);
create index if not exists shared_experiences_private_space_id_fkx on public.shared_experiences (private_space_id);
create index if not exists shared_trips_created_by_fkx on public.shared_trips (created_by);
create index if not exists shared_trips_traveler_id_fkx on public.shared_trips (traveler_id);
create index if not exists space_counters_created_by_fkx on public.space_counters (created_by);
create index if not exists space_counters_linked_counter_id_fkx on public.space_counters (linked_counter_id);
create index if not exists space_counters_memory_id_fkx on public.space_counters (memory_id);
create index if not exists space_counters_place_id_fkx on public.space_counters (place_id);
create index if not exists space_events_created_by_fkx on public.space_events (created_by);
create index if not exists space_events_for_user_id_fkx on public.space_events (for_user_id);
create index if not exists space_holiday_sources_configured_by_fkx on public.space_holiday_sources (configured_by);
create index if not exists space_invitations_accepted_by_fkx on public.space_invitations (accepted_by);
create index if not exists space_invitations_invited_by_fkx on public.space_invitations (invited_by);
create index if not exists space_notifications_activity_id_fkx on public.space_notifications (activity_id);
create index if not exists space_notifications_actor_id_fkx on public.space_notifications (actor_id);
create index if not exists space_notifications_calendar_event_id_fkx on public.space_notifications (calendar_event_id);
create index if not exists space_notifications_experience_id_fkx on public.space_notifications (experience_id);
create index if not exists space_notifications_memory_id_fkx on public.space_notifications (memory_id);
create index if not exists space_notifications_occasion_id_fkx on public.space_notifications (occasion_id);
create index if not exists space_notifications_space_id_fkx on public.space_notifications (space_id);
create index if not exists space_notifications_trip_id_fkx on public.space_notifications (trip_id);
create index if not exists space_special_dates_created_by_fkx on public.space_special_dates (created_by);
create index if not exists space_special_dates_person_id_fkx on public.space_special_dates (person_id);
create index if not exists space_tags_created_by_fkx on public.space_tags (created_by);
create index if not exists spaces_created_by_fkx on public.spaces (created_by);
create index if not exists task_checklist_checks_user_id_fkx on public.task_checklist_checks (user_id);
create index if not exists task_checklist_items_created_by_fkx on public.task_checklist_items (created_by);
create index if not exists task_checklist_items_legacy_assigned_to_fkx on public.task_checklist_items (legacy_assigned_to);
create index if not exists tasks_assigned_to_fkx on public.tasks (assigned_to);
create index if not exists trip_attachments_created_by_fkx on public.trip_attachments (created_by);
create index if not exists trip_attachments_item_id_fkx on public.trip_attachments (item_id);
create index if not exists trip_flight_options_created_by_fkx on public.trip_flight_options (created_by);
create index if not exists trip_items_created_by_fkx on public.trip_items (created_by);
create index if not exists trip_messages_created_by_fkx on public.trip_messages (created_by);
create index if not exists trip_revisions_changed_by_fkx on public.trip_revisions (changed_by);

-- ---------------------------------------------------------------- 4. row security evaluated once
drop policy if exists special_dates_insert on public.space_special_dates;
create policy special_dates_insert on public.space_special_dates for insert to authenticated
  with check (created_by = (select auth.uid()) and exists (select 1 from public.space_members m
    where m.space_id = space_special_dates.space_id and m.user_id = (select auth.uid())));
drop policy if exists special_dates_select on public.space_special_dates;
create policy special_dates_select on public.space_special_dates for select to authenticated
  using (exists (select 1 from public.space_members m
    where m.space_id = space_special_dates.space_id and m.user_id = (select auth.uid())));
drop policy if exists special_dates_update on public.space_special_dates;
create policy special_dates_update on public.space_special_dates for update to authenticated
  using (exists (select 1 from public.space_members m
    where m.space_id = space_special_dates.space_id and m.user_id = (select auth.uid())))
  with check (exists (select 1 from public.space_members m
    where m.space_id = space_special_dates.space_id and m.user_id = (select auth.uid())));
drop policy if exists "Diagnostics limited writer can insert caller errors" on public.client_errors;
create policy "Diagnostics limited writer can insert caller errors" on public.client_errors for insert to onespace_error_writer
  with check (user_id is not null and user_id = (select (coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')))::uuid));

-- ---------------------------------------------------------------- 5. Command Center key check
create or replace function public.ops_set_support_status(p_key text, p_channel text, p_id uuid, p_status text, p_outcome text, p_note text, p_by text)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare want text; old_status text; found boolean := false;
begin
  select key_sha256 into want from private.support_ops_key where id = 1;
  if want is null or encode(extensions.digest(coalesce(p_key, ''), 'sha256'), 'hex') <> want then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if p_channel not in ('app','website') or p_status not in ('new','in_progress','answered','closed')
     or (p_outcome is not null and p_outcome not in ('solved','not_a_bug','feature_request','duplicate','no_reply','other'))
     or char_length(coalesce(p_note, '')) > 1000 or char_length(coalesce(p_by, '')) not between 3 and 200 then
    raise exception 'invalid request' using errcode = '22023';
  end if;
  if p_status = 'closed' and p_outcome is null then
    raise exception 'closing a ticket needs an outcome' using errcode = '22023';
  end if;
  if p_channel = 'app' then
    select status into old_status from public.support_requests where id = p_id for update;
    found := found or old_status is not null;
    update public.support_requests set status = p_status, outcome = p_outcome,
      resolution_note = nullif(btrim(coalesce(p_note, '')), ''), status_changed_at = now(), status_changed_by = p_by
      where id = p_id;
  else
    select status into old_status from public.public_support_requests where id = p_id for update;
    found := found or old_status is not null;
    update public.public_support_requests set status = p_status, outcome = p_outcome,
      resolution_note = nullif(btrim(coalesce(p_note, '')), ''), status_changed_at = now(), status_changed_by = p_by
      where id = p_id;
  end if;
  if not found then raise exception 'ticket not found' using errcode = 'P0002'; end if;
  insert into private.support_status_log(channel, request_id, old_status, new_status, outcome, changed_by)
    values (p_channel, p_id, old_status, p_status, p_outcome, p_by);
  return jsonb_build_object('status', p_status, 'outcome', p_outcome, 'changed_at', now());
end $function$;

-- ---------------------------------------------------------------- 6. one search call
-- p_couple: the current couple space (null when not paired); couple-only
-- sections return nothing without it, as the app did. Results keep the app's
-- section order (ord) and destination ids (a tag opens its activity, a trip
-- item or document opens its trip).
create or replace function public.search_everything(p_term text, p_section text default 'All', p_couple uuid default null)
returns table(ord int, kind text, id uuid, title text)
language plpgsql stable security invoker set search_path = '' as $$
declare t text := left(btrim(coalesce(p_term, '')), 100); p text; s text := coalesce(p_section, 'All');
begin
  if char_length(t) < 2 then return; end if;
  p := '%' || replace(replace(replace(t, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  return query
  (select 0, 'Activity'::text, a.id, a.title::text from public.activities a
    where s in ('All','Activity') and a.archived_at is null and a.title ilike p order by a.updated_at desc limit 12)
  union all (select 1, 'Calendar', e.id, e.title::text from public.space_events e
    where s in ('All','Calendar') and e.archived_at is null and e.title ilike p order by e.event_date limit 12)
  union all (select 2, 'To-do', k.id, k.title::text from public.tasks k
    where s in ('All','To-do') and k.migrated_to_list is null and k.title ilike p limit 12)
  union all (select 3, 'Note', n.id, n.title::text from public.notes n
    where s in ('All','Note') and n.archived_at is null and n.title ilike p limit 12)
  union all (select 4, 'Letter', l.id, l.title::text from public.couple_letters l
    where s in ('All','Letter') and p_couple is not null and l.space_id = p_couple and l.status = 'sent' and l.title ilike p limit 12)
  union all (select 5, 'Tag', c.activity_id, '#' || c.label from public.activity_components c
    join public.activities a on a.id = c.activity_id
    where s in ('All','Tag') and c.kind = 'tag' and c.archived_at is null and a.archived_at is null and c.label ilike p limit 12)
  union all (select 6, 'Trip', r.id, r.title::text from public.shared_trips r
    where s in ('All','Trip') and p_couple is not null and r.space_id = p_couple and r.archived_at is null and r.title ilike p limit 12)
  union all (select 7, 'Experience', x.id, x.title::text from public.shared_experiences x
    where s in ('All','Experience') and p_couple is not null and x.space_id = p_couple and x.archived_at is null and x.title ilike p limit 12)
  union all (select 8, 'Trip item', i.trip_id, i.title::text from public.trip_items i
    where s in ('All','Trip item') and p_couple is not null and i.archived_at is null and i.title ilike p limit 12)
  union all (select 9, 'Travel document', d.trip_id, d.title::text from public.trip_attachments d
    where s in ('All','Travel document') and p_couple is not null and d.archived_at is null and d.title ilike p limit 12)
  union all (select 10, 'Occasion', o.id, o.title::text from public.occasion_plans o
    where s in ('All','Occasion') and p_couple is not null and o.space_id = p_couple and o.archived_at is null and o.title ilike p limit 12)
  union all (select 11, 'Reminder', m.id, m.title::text from public.reminders m
    where s in ('All','Reminder') and m.archived_at is null and m.title ilike p limit 12)
  union all (select 12, 'Memory', y.id, y.title::text from public.memories y
    where s in ('All','Memory') and y.archived_at is null and y.title ilike p limit 12)
  union all (select 13, 'Activity', a.id, a.title::text from public.activities a
    where s in ('All','Activity') and a.archived_at is null and a.body ilike p limit 12)
  union all (select 14, 'Calendar', e.id, e.title::text from public.space_events e
    where s in ('All','Calendar') and e.archived_at is null and e.details ilike p limit 12)
  union all (select 15, 'Experience', x.id, x.title::text from public.shared_experiences x
    where s in ('All','Experience') and p_couple is not null and x.space_id = p_couple and x.archived_at is null and x.description ilike p limit 12)
  union all (select 16, 'Note', n.id, n.title::text from public.notes n
    where s in ('All','Note') and n.archived_at is null and n.body ilike p limit 12)
  union all (select 17, 'Memory', y.id, y.title::text from public.memories y
    where s in ('All','Memory') and y.archived_at is null and y.body ilike p limit 12)
  union all (select 18, 'Reminder', m.id, m.title::text from public.reminders m
    where s in ('All','Reminder') and m.archived_at is null and m.details ilike p limit 12)
  union all (select 19, 'Contact', g.id, g.label::text from public.saved_contacts g
    where s in ('All','Contact') and g.archived_at is null and g.label ilike p limit 12)
  union all (select 20, 'Item to sort', z.id, z.title::text from public.items_to_sort z
    where s in ('All','Item to sort') and p_couple is not null and z.space_id = p_couple and z.archived_at is null
      and z.sorted_at is null and z.title ilike p limit 12);
end $$;
revoke all on function public.search_everything(text, text, uuid) from public, anon;
grant execute on function public.search_everything(text, text, uuid) to authenticated;

-- ================================================================ 0338
-- Owner decisions: a removed item is restorable for 30 days, then cleared for
-- good with its children, version history and files; either partner restores a
-- removed shared item; history of kept items is trimmed after 1 year but the
-- latest 5 versions of every item are always kept (yearly events and items
-- changed rarely keep their history). Deleted accounts keep their own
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
           ('experience','shared_experiences'),('memory','memories'),('note','notes'),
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
  if p_table not in ('activities','daily_checkins','saved_contacts','space_events','shared_experiences',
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
    url := 'https://letcgxbnblohhfyeuigz.supabase.co/functions/v1/onespace-retention-file-purge',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-onespace-qa-media-purge-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'onespace_qa_media_purge_secret' limit 1)),
    body := '{}'::jsonb, timeout_milliseconds := 30000)
  where exists (select 1 from private.retention_file_queue q where q.deleted_at is null and q.attempts < 10);
$c$);

-- ================================================================ 0339 part 1 (time zones)
create table if not exists private.time_zone_names (name text primary key);
alter table private.time_zone_names enable row level security;
revoke all on private.time_zone_names from public, anon, authenticated;

create or replace function private.refresh_time_zone_names()
returns integer language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  insert into private.time_zone_names(name)
  select distinct z.name from pg_catalog.pg_timezone_names z
  on conflict (name) do nothing;
  delete from private.time_zone_names t
   where not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = t.name);
  select count(*) into n from private.time_zone_names;
  return n;
end $$;
revoke all on function private.refresh_time_zone_names() from public, anon, authenticated;
select private.refresh_time_zone_names();

select cron.unschedule(jobid) from cron.job where jobname = 'onespace-time-zone-names';
select cron.schedule('onespace-time-zone-names', '53 2 * * 0', $$select private.refresh_time_zone_names()$$);

-- The functions run as their callers (or as definer); both can read the list.
grant usage on schema private to authenticated;
grant select on private.time_zone_names to authenticated;
create policy time_zone_names_read on private.time_zone_names for select to authenticated using (true);

-- Same function bodies, with the zone check reading the cached table.
do $rewrite$
declare f record; def text;
begin
  for f in
    select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public','private')
       and p.proname in ('onespace_my_attention','onespace_coming_up','reminder_next_occurrence',
                         'reminder_quiet_until','send_due_gestures')
       and p.prosrc like '%pg_catalog.pg_timezone_names%'
  loop
    def := pg_get_functiondef(f.oid);
    def := replace(def, 'pg_catalog.pg_timezone_names', 'private.time_zone_names');
    execute def;
  end loop;
end $rewrite$;
