-- 0341 (29 Nov 2026, D146): scale — change log reads use the space index.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- Load test: the change log of a list (e.g. all note history) took 0.6-6.7 s
-- with 300,000 history rows, because each row was checked against its record
-- one by one. Three history policies only show a row when its record is
-- readable AND the record's space equals the row's space; every one of those
-- record tables (notes, tasks, goals, memories, calendar, reminders, occasions,
-- experiences, trips, contacts, check-ins, check-in requests, activities,
-- experience comments) only lets a person read a shared-space record in their
-- own spaces (checked on QA 29 Nov 2026). So "space_id is one of my spaces"
-- already follows from these policies; stating it lets the index find the rows.
-- Who sees what does not change. Items-to-sort history is left as it was (its
-- policy also shows a person's own items outside their current spaces).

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
