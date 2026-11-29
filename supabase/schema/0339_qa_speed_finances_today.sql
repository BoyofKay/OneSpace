-- 0339 (29 Nov 2026, D145): speed — one-call Finances load, cached time-zone names.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- Measured on QA (owner's phone, last 24 h): 3,424 requests, average 475 ms at
-- the API edge; Finances opened with 23 separate requests (plus up to 3 more);
-- Today's server work took ~0.5 s, of which each time-zone check
-- (pg_timezone_names, read from disk on every call) cost ~50 ms.
--
-- 1. private.time_zone_names: the valid zone names, kept in a table and
--    refreshed weekly. The five functions that checked a zone against
--    pg_timezone_names now read this table (same rule, same names).
-- 2. public.fin_snapshot(): everything the Finances screens load, in one call.
--    It runs as the caller (security invoker), so row security decides what it
--    returns exactly as the separate requests did. Money stays text (exact).

-- ---------------------------------------------------------------- 1. time zones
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

-- ---------------------------------------------------------------- 2. Finances in one call
create or replace function public.fin_snapshot(p_rate_days date[] default null)
returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare me uuid := auth.uid(); partner uuid; out jsonb; perm_ids uuid[]; days date[];
begin
  if me is null then raise exception 'Sign in first' using errcode = '42501'; end if;

  select m2.user_id into partner
    from public.space_members m1
    join public.space_members m2 on m2.space_id = m1.space_id and m2.user_id <> me
   where m1.user_id = me and private.qa_is_current_partner(m2.user_id)
   limit 1;

  select coalesce(array_agg(p.id), '{}') into perm_ids
    from public.fin_item_permissions p where p.owner_id = me and p.revoked_at is null;

  out := jsonb_build_object(
    'items', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at), '[]') from (
      select i.id, i.kind, i.title, i.notes, i.category_id, i.provider_id, i.currency, i.amount::text amount,
        i.support_to, i.support_partner, i.from_partner_support, i.income_type, i.payer, i.into_account_id,
        i.credit_limit::text credit_limit, i.statement_day, i.min_percent::text min_percent, i.min_amount::text min_amount,
        i.amount_kind, i.first_due_on, i.frequency, i.interval_months, i.due_day, i.second_due_day, i.change_kind,
        i.change_amount::text change_amount, i.change_percent::text change_percent, i.change_every_months,
        i.balloon_amount::text balloon_amount, i.end_kind, i.end_on, i.payment_count, i.paid_before_count,
        i.auto_paid, i.reminder_days_before, i.reminders_on, i.payment_link, i.paused_on, i.archived_at, i.created_at
      from public.fin_items i where i.created_by = me) x),
    'payments', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at, x.id), '[]') from (
      select p.id, p.item_id, p.occurrence_no, p.due_on, p.currency, p.expected_amount::text expected_amount,
        p.status, p.actual_amount::text actual_amount, p.paid_on, p.combined_id, p.note, p.created_at
      from public.fin_payments p where p.created_by = me) x),
    'corrections', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at, x.id), '[]') from (
      select c.id, c.payment_id, c.status, c.actual_amount::text actual_amount, c.reason, c.created_at
      from public.fin_payment_corrections c where c.created_by = me) x),
    'providers', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'name', v.name) order by v.name), '[]')
      from public.fin_providers v where v.created_by = me and v.archived_at is null),
    'categories', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'built_in_key', c.built_in_key)), '[]')
      from public.fin_categories c where c.created_by = me and c.archived_at is null),
    'budgets', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'scope', b.scope, 'category_id', b.category_id,
        'item_id', b.item_id, 'currency', b.currency, 'amount', b.amount::text)), '[]')
      from public.fin_budgets b where b.created_by = me and b.archived_at is null),
    'alerts', (select coalesce(jsonb_agg(jsonb_build_object('budget_key', a.budget_key, 'month', a.month, 'level', a.level)), '[]')
      from public.fin_budget_alerts a where a.created_by = me),
    'totals', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at, x.id), '[]') from (
      select t.id, t.category_id, t.month, t.currency, t.amount::text amount, t.created_at
      from public.fin_spending_totals t where t.created_by = me) x),
    'reserves', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at), '[]') from (
      select r.id, r.title, r.currency, r.target_amount::text target_amount, r.per_pay_amount::text per_pay_amount,
        r.start_on, r.needed_on, r.source_item_id, r.for_item_id, r.created_at
      from public.fin_reserves r where r.created_by = me and r.archived_at is null) x),
    'settings', (select coalesce(jsonb_agg(jsonb_build_object('month_end_prompt', s.month_end_prompt,
        'amounts_on_lock_screen', s.amounts_on_lock_screen, 'biometric_lock', s.biometric_lock)), '[]')
      from public.fin_settings s where s.owner_id = me),
    'fx', (select coalesce(jsonb_agg(jsonb_build_object('day', f.day, 'rates', f.rates)), '[]')
      from (select day, rates from public.fin_fx_rates order by day desc limit 1) f),
    'accounts', (select coalesce(jsonb_agg(to_jsonb(x) order by x.name), '[]') from (
      select a.id, a.name, a.currency, a.kind, a.balance::text balance, a.balance_on
      from public.fin_accounts a where a.created_by = me and a.archived_at is null) x),
    'transfers', (select coalesce(jsonb_agg(to_jsonb(x) order by x.on_date desc, x.id), '[]') from (
      select t.id, t.kind, t.on_date, t.from_account_id, t.to_account_id, t.from_currency, t.from_amount::text from_amount,
        t.to_currency, t.to_amount::text to_amount, t.fee_currency, t.fee_amount::text fee_amount, t.recipient,
        t.support_item_id, t.reverses_id, t.note, t.created_at
      from public.fin_transfers t where t.created_by = me) x),
    'my_shares', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'item_id', p.item_id, 'grantee_id', p.grantee_id,
        'share_role', p.share_role, 'share_amount', p.share_amount::text, 'share_percent', p.share_percent::text,
        'accepted_at', p.accepted_at, 'revoked_at', p.revoked_at, 'created_at', p.created_at)), '[]')
      from public.fin_item_permissions p where p.owner_id = me and p.revoked_at is null),
    'shared_with_me', public.fin_shared_with_me(),
    'share_payments', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at, x.id), '[]') from (
      select s.id, s.permission_id, s.occurrence_no, s.due_on, s.expected_amount::text expected_amount, s.status,
        s.actual_amount::text actual_amount, s.created_at
      from public.fin_share_payments s where s.created_by = me) x),
    'partner_share_payments', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from (
      select s.id, s.permission_id, s.occurrence_no, s.due_on, s.expected_amount::text expected_amount, s.status,
        s.actual_amount::text actual_amount
      from public.fin_share_payments s where s.permission_id = any(perm_ids) and s.created_by <> me) x),
    'statements', (select coalesce(jsonb_agg(to_jsonb(x) order by x.statement_on, x.id), '[]') from (
      select s.id, s.item_id, s.statement_on, s.due_on, s.balance::text balance, s.minimum_due::text minimum_due,
        s.charges::text charges, s.reverses_id
      from public.fin_card_statements s where s.created_by = me) x),
    'card_payments', (select coalesce(jsonb_agg(to_jsonb(x) order by x.paid_on, x.id), '[]') from (
      select c.id, c.statement_id, c.item_id, c.paid_on, c.amount::text amount, c.to_charges::text to_charges, c.reverses_id
      from public.fin_card_payments c where c.created_by = me) x),
    'goals', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at), '[]') from (
      select g.id, g.created_by, g.title, g.currency, g.target_amount::text target_amount, g.target_on,
        g.shared_with_partner, g.archived_at, g.created_at
      from public.fin_goals g) x),
    'contributions', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at, x.id), '[]') from (
      select c.id, c.goal_id, c.created_by, c.goal_title_snapshot, c.currency, c.amount::text amount, c.on_date,
        c.reverses_id, c.created_at
      from public.fin_goal_contributions c) x),
    'share_corrections', (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at), '[]') from (
      select c.share_payment_id, c.created_by, c.status, c.actual_amount::text actual_amount, c.reason, c.created_at
      from public.fin_share_corrections c) x),
    'partner_id', partner,
    'partner_currency', (select p.preferred_currency from public.profiles p
      where p.id = partner and p.preferred_currency ~ '^[A-Z]{3}$')
  );

  -- Rates of past days (gap 4): the days of my payments and goal entries in the
  -- last 400 days, or the days the app asks for.
  days := coalesce(p_rate_days, (
    select array_agg(distinct d order by d) from (
      select p.due_on d from public.fin_payments p where p.created_by = me and p.due_on >= current_date - 400
      union select c.on_date from public.fin_goal_contributions c where c.on_date >= current_date - 400) z));
  if days is not null and cardinality(days) > 0 then
    out := out || jsonb_build_object('rates_on', public.fin_rates_on(days[greatest(1, cardinality(days) - 399):]));
  else
    out := out || jsonb_build_object('rates_on', '{}'::jsonb);
  end if;
  return out;
end $$;
revoke all on function public.fin_snapshot(date[]) from public, anon;
grant execute on function public.fin_snapshot(date[]) to authenticated;
