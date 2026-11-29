-- 0337 (29 Nov 2026, D142): System audit — resources, indexes, search, security.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- 1. Scheduled-job history (cron.job_run_details) was 40% of the database and
--    grew without limit: keep 14 days, cleared nightly.
-- 2. The push worker was called every minute and the two media-purge workers
--    every five minutes even with nothing to do (about 2,000 edge-function
--    calls a day). They are now called only when work is waiting.
-- 3. Every foreign key has an index (121 were missing; deletes of an account
--    or a space scanned whole tables). The seven finance owner indexes that
--    0336 named after existing indexes (so they were skipped) are included.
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
    url := 'https://ugwrpeduzyzrujkizqfo.supabase.co/functions/v1/onespace-push-delivery',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-onespace-push-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'onespace_push_worker_secret' limit 1)),
    body := '{}'::jsonb, timeout_milliseconds := 15000)
  where exists (select 1 from private.push_outbox o
    where o.state in ('pending', 'leased') and o.next_attempt_at <= now() and o.attempts < 8
      and (o.state = 'pending' or o.lease_until < now()));
$c$);

select cron.alter_job((select jobid from cron.job where jobname = 'onespace-qa-shared-media-purge'), command := $c$
  select net.http_post(
    url := 'https://ugwrpeduzyzrujkizqfo.supabase.co/functions/v1/onespace-qa-shared-media-purge',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-onespace-qa-media-purge-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'onespace_qa_media_purge_secret' limit 1)),
    body := '{}'::jsonb, timeout_milliseconds := 30000)
  where exists (select 1 from public.qa_shared_media_purge_queue q where q.deleted_at is null);
$c$);

select cron.alter_job((select jobid from cron.job where jobname = 'onespace-qa-account-private-media-purge'), command := $c$
  select net.http_post(
    url := 'https://ugwrpeduzyzrujkizqfo.supabase.co/functions/v1/onespace-qa-account-private-media-purge',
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
create index if not exists fin_accounts_created_by_fkx on public.fin_accounts (created_by);
create index if not exists fin_budgets_created_by_fkx on public.fin_budgets (created_by);
create index if not exists fin_card_payments_private_space_id_fkx on public.fin_card_payments (private_space_id);
create index if not exists fin_card_statements_private_space_id_fkx on public.fin_card_statements (private_space_id);
create index if not exists fin_categories_created_by_fkx on public.fin_categories (created_by);
create index if not exists fin_items_created_by_fkx on public.fin_items (created_by);
create index if not exists fin_providers_created_by_fkx on public.fin_providers (created_by);
create index if not exists fin_reserves_created_by_fkx on public.fin_reserves (created_by);
create index if not exists fin_share_corrections_private_space_id_fkx on public.fin_share_corrections (private_space_id);
create index if not exists fin_transfers_created_by_fkx on public.fin_transfers (created_by);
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
