-- QA LOAD TEST SEED (29 Nov 2026, D146). QA ONLY: ugwrpeduzyzrujkizqfo.
-- Never run on Production. Remove everything with qa_load_test_cleanup.sql.
--
-- Made-up couples, marked three ways: emails loadtest+<n><a|b>@onespace.invalid
-- (a reserved domain, so mail can never reach anyone), the tracking tables
-- private.loadtest_users / private.loadtest_spaces, and space names
-- "Load test <n>". Accounts have no password, so nobody can sign in as them.
--
-- Usage (one call per batch, e.g. 250 couples):
--   select private.loadtest_seed(1, 250);            -- accounts + couples, real triggers
--   set local session_replication_role = replica;      -- same call: content without triggers
--   select private.loadtest_seed_content(1, 250);
--   ... next batch ...;  analyze;
-- (QA allows session_replication_role only through a SET statement, not set_config.)
--
-- Accounts and couples go through the real sign-up and pairing triggers
-- (profile, personal space, founder rules, pairing guards). The bulk content
-- is written with session_replication_role = replica (no triggers), per couple:
-- 30 reminders (+ recipients), 30 tasks, 20 notes, 10 memories, 8 calendar
-- events, 60 check-ins, 160 notices, 100 history rows, 16 finance items with
-- 12 months of payments each (~620 rows per couple).

create table if not exists private.loadtest_users(
  user_id uuid primary key, couple_no int not null, side char(1) not null,
  unique (couple_no, side));
create table if not exists private.loadtest_spaces(
  space_id uuid primary key, couple_no int not null unique);
alter table private.loadtest_users enable row level security;
alter table private.loadtest_spaces enable row level security;
revoke all on private.loadtest_users, private.loadtest_spaces from public, anon, authenticated;

create or replace function private.loadtest_seed(p_from int, p_to int)
returns jsonb language plpgsql set search_path = '' as $$
declare n_users int; n_rows bigint := 0; k bigint;
begin
  if current_setting('request.jwt.claims', true) is not null
     and current_setting('request.jwt.claims', true) <> '' then
    raise exception 'Run as the database owner only';
  end if;
  if (select count(*) from auth.users where email not like 'loadtest+%@onespace.invalid') > 50 then
    raise exception 'This looks like a real database; load test seed is for QA only';
  end if;

  -- 1. accounts (real sign-up triggers)
  insert into private.loadtest_users(user_id, couple_no, side)
  select gen_random_uuid(), g, s from generate_series(p_from, p_to) g, unnest(array['a','b']) s
  on conflict (couple_no, side) do nothing;

  insert into auth.users(instance_id, id, aud, role, email, encrypted_password,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  select '00000000-0000-0000-0000-000000000000', u.user_id, 'authenticated', 'authenticated',
    'loadtest+' || u.couple_no || u.side || '@onespace.invalid', '',
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('display_name', 'LT ' || u.couple_no || upper(u.side)),
    now() - make_interval(days => (random() * 400)::int), now()
  from private.loadtest_users u
  where u.couple_no between p_from and p_to
    and not exists (select 1 from auth.users x where x.id = u.user_id);
  get diagnostics n_users = row_count;

  -- Made-up accounts never take founder places.
  update auth.users set raw_app_meta_data = raw_app_meta_data - 'onespace_founder_offer',
         raw_user_meta_data = raw_user_meta_data - 'founder'
   where id in (select user_id from private.loadtest_users where couple_no between p_from and p_to);

  update public.profiles p set
    time_zone = (array['Asia/Riyadh','Asia/Seoul','Europe/London','America/New_York','Asia/Dubai'])[1 + u.couple_no % 5],
    preferred_currency = (array['SAR','KRW','GBP','USD','AED'])[1 + u.couple_no % 5]
  from private.loadtest_users u
  where p.id = u.user_id and u.couple_no between p_from and p_to;

  -- 2. couples (real pairing triggers)
  insert into private.loadtest_spaces(space_id, couple_no)
  select gen_random_uuid(), g from generate_series(p_from, p_to) g
  on conflict (couple_no) do nothing;

  create temp table lt_c on commit drop as
  select s.space_id sid, a.user_id ua, b.user_id ub, s.couple_no cn,
         (array['SAR','KRW','GBP','USD','AED'])[1 + s.couple_no % 5] cur
    from private.loadtest_spaces s
    join private.loadtest_users a on a.couple_no = s.couple_no and a.side = 'a'
    join private.loadtest_users b on b.couple_no = s.couple_no and b.side = 'b'
   where s.couple_no between p_from and p_to
     and not exists (select 1 from public.spaces x where x.id = s.space_id);

  insert into public.spaces(id, name, created_by, relationship_mode)
  select sid, 'Load test ' || cn, ua, 'living_together' from lt_c;
  insert into public.space_members(space_id, user_id)
  select sid, ua from lt_c union all select sid, ub from lt_c;

  return jsonb_build_object('couples', (select count(*) from lt_c), 'accounts', n_users);
end $$;
revoke all on function private.loadtest_seed(int, int) from public, anon, authenticated;

-- 3. content (bulk). Call right after SET LOCAL session_replication_role = replica.
create or replace function private.loadtest_seed_content(p_from int, p_to int)
returns jsonb language plpgsql set search_path = '' as $$
declare n_rows bigint := 0; k bigint;
begin
  if current_setting('session_replication_role') <> 'replica' then
    raise exception 'Run SET LOCAL session_replication_role = replica first';
  end if;
  create temp table lt_c on commit drop as
  select s.space_id sid, a.user_id ua, b.user_id ub, s.couple_no cn,
         (array['SAR','KRW','GBP','USD','AED'])[1 + s.couple_no % 5] cur
    from private.loadtest_spaces s
    join private.loadtest_users a on a.couple_no = s.couple_no and a.side = 'a'
    join private.loadtest_users b on b.couple_no = s.couple_no and b.side = 'b'
   where s.couple_no between p_from and p_to
     and not exists (select 1 from public.notes x where x.space_id = s.space_id);

  create temp table lt_p on commit drop as   -- one row per person
  select sid, ua uid, ub partner, cn, cur from lt_c
  union all select sid, ub, ua, cn, cur from lt_c;

  with r as (
    insert into public.reminders(id, space_id, created_by, title, details, due_at, visibility, audience, urgent, created_at, updated_at)
    select gen_random_uuid(), c.sid, case when g % 2 = 0 then c.ua else c.ub end, 'Reminder ' || g,
      'Made-up load test reminder', now() + make_interval(days => (random() * 120 - 60)::int, hours => g),
      'shared', 'both', false, now() - interval '30 days', now()
    from lt_c c, generate_series(1, 20) g
    returning id, space_id, due_at)
  insert into public.reminder_recipients(reminder_id, recipient_id, state, next_alert_at)
  select r.id, m.user_id, case when r.due_at < now() then 'done' else 'pending' end,
         case when r.due_at >= now() then r.due_at end
  from r join public.space_members m on m.space_id = r.space_id;
  get diagnostics k = row_count; n_rows := n_rows + k * 3 / 2;

  with r as (
    insert into public.reminders(id, private_space_id, created_by, title, due_at, visibility, audience, urgent, created_at, updated_at)
    select gen_random_uuid(), p.uid, p.uid, 'My reminder ' || g,
      now() + make_interval(days => (random() * 120 - 60)::int), 'private', 'me', false, now() - interval '20 days', now()
    from lt_p p, generate_series(1, 5) g
    returning id, private_space_id, due_at)
  insert into public.reminder_recipients(reminder_id, recipient_id, state, next_alert_at)
  select r.id, r.private_space_id, case when r.due_at < now() then 'done' else 'pending' end,
         case when r.due_at >= now() then r.due_at end from r;
  get diagnostics k = row_count; n_rows := n_rows + k * 2;

  insert into public.tasks(space_id, created_by, title, status, visibility, priority, target_date, created_at, updated_at)
  select c.sid, case when g % 2 = 0 then c.ua else c.ub end, 'Task ' || g,
    case when g % 3 = 0 then 'completed' else 'open' end, 'shared', 'normal',
    current_date + (random() * 60 - 20)::int, now() - interval '40 days', now()
  from lt_c c, generate_series(1, 20) g;
  get diagnostics k = row_count; n_rows := n_rows + k;
  insert into public.tasks(private_space_id, created_by, title, status, visibility, priority, created_at, updated_at)
  select p.uid, p.uid, 'My task ' || g, 'open', 'private', 'normal', now() - interval '10 days', now()
  from lt_p p, generate_series(1, 5) g;
  get diagnostics k = row_count; n_rows := n_rows + k;

  insert into public.notes(space_id, created_by, title, body, visibility, created_at, updated_at)
  select c.sid, case when g % 2 = 0 then c.ua else c.ub end, 'Note ' || g || ' groceries plans',
    repeat('Made-up note text for the load test, about trips, food and plans. ', 8),
    'shared', now() - make_interval(days => g * 5), now() - make_interval(days => g)
  from lt_c c, generate_series(1, 12) g;
  get diagnostics k = row_count; n_rows := n_rows + k;
  insert into public.notes(private_space_id, created_by, title, body, visibility, created_at, updated_at)
  select p.uid, p.uid, 'Private note ' || g, repeat('Private made-up text. ', 10), 'private', now() - interval '15 days', now()
  from lt_p p, generate_series(1, 4) g;
  get diagnostics k = row_count; n_rows := n_rows + k;

  insert into public.memories(space_id, created_by, title, body, memory_date, visibility, memory_type, created_at, updated_at)
  select c.sid, case when g % 2 = 0 then c.ua else c.ub end, 'Memory ' || g, 'A made-up day out.',
    current_date - g * 30, 'shared', 'story', now() - make_interval(days => g * 30), now()
  from lt_c c, generate_series(1, 10) g;
  get diagnostics k = row_count; n_rows := n_rows + k;

  insert into public.space_events(space_id, created_by, title, event_date, kind, recurrence, visibility, created_at, updated_at)
  select c.sid, c.ua, case when g <= 2 then 'Anniversary ' || g else 'Dinner ' || g end,
    current_date + (random() * 90 - 10)::int, case when g <= 2 then 'occasion' else 'event' end,
    case when g <= 2 then 'yearly' else 'none' end, 'shared', now() - interval '60 days', now()
  from lt_c c, generate_series(1, 8) g;
  get diagnostics k = row_count; n_rows := n_rows + k;

  insert into public.daily_checkins(space_id, created_by, checkin_date, mood, message, visibility, created_at, updated_at)
  select p.sid, p.uid, current_date - d, 1 + (d + p.cn) % 5, 'Fine today', 'shared',
    now() - make_interval(days => d), now() - make_interval(days => d)
  from lt_p p, generate_series(0, 29) d;
  get diagnostics k = row_count; n_rows := n_rows + k;

  insert into public.space_notifications(space_id, recipient_id, actor_id, kind, object_kind, object_id, headline, created_at, read_at)
  select p.sid, p.uid, p.partner, 'reminder', 'reminder', gen_random_uuid(), 'A made-up reminder',
    now() - make_interval(hours => g * 9), case when g > 8 then now() - make_interval(hours => g * 9 - 1) end
  from lt_p p, generate_series(1, 80) g;
  get diagnostics k = row_count; n_rows := n_rows + k;

  insert into public.record_action_history(space_id, record_kind, record_id, actor_id, action, happened_at)
  select c.sid, 'note', gen_random_uuid(), c.ua, case when g % 4 = 0 then 'created' else 'edited' end,
    now() - make_interval(hours => g * 13)
  from lt_c c, generate_series(1, 100) g;
  get diagnostics k = row_count; n_rows := n_rows + k;

  with i as (
    insert into public.fin_items(id, private_space_id, created_by, kind, title, currency, amount, amount_kind,
      first_due_on, frequency, due_day, change_kind, end_kind, paid_before_count, auto_paid,
      reminder_days_before, reminders_on, created_at, updated_at)
    select gen_random_uuid(), p.uid, p.uid, 'bill', 'Bill ' || g, p.cur, (50 + g * 37)::numeric, 'fixed',
      (date_trunc('month', current_date) - interval '11 months')::date + (g - 1), 'monthly', g, 'none', 'never', 0, false,
      2, true, now() - interval '1 year', now()
    from lt_p p, generate_series(1, 8) g
    returning id, private_space_id, currency, amount, first_due_on)
  insert into public.fin_payments(item_id, private_space_id, created_by, occurrence_no, due_on, currency,
    expected_amount, status, actual_amount, paid_on, created_at)
  select i.id, i.private_space_id, i.private_space_id, o, (i.first_due_on + make_interval(months => o - 1))::date,
    i.currency, i.amount, case when o = 12 then 'not_done' else 'done' end,
    case when o = 12 then null else i.amount end,
    case when o = 12 then null else (i.first_due_on + make_interval(months => o - 1))::date end, now()
  from i, generate_series(1, 12) o;
  get diagnostics k = row_count; n_rows := n_rows + k + k / 12;

  return jsonb_build_object('couples', (select count(*) from lt_c), 'content_rows', n_rows);
end $$;
revoke all on function private.loadtest_seed_content(int, int) from public, anon, authenticated;
