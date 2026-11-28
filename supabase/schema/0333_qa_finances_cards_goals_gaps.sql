-- 0333 (28 Nov 2026, D139+): OneSpace Finances iteration 4 + gap fixes.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- 1. Credit cards (iteration 4): fin_items kind 'card' (limit, statement day,
--    minimum rule); statements and card payments are insert-only (A9); each
--    payment can say how much went to charges (interest and fees).
-- 2. Savings goals (A2, A6): a goal belongs to its creator; when shared with
--    the current partner, each partner logs their own portion. No joint pot.
--    Contributions live in the contributor's own storage and are kept after a
--    separation (with the goal's name).
-- 3. Gap fixes: corrections for a partner's own share payments; reminders for
--    a partner's share of a shared bill; daily rates of past days on request;
--    account balance as last checked; owner reads the partner's share status
--    (already allowed by 0330) — no change needed there.

-- ---------------------------------------------------------------- 1. credit cards
alter table public.fin_items drop constraint if exists fin_items_kind_check;
alter table public.fin_items add constraint fin_items_kind_check
  check (kind in ('bill', 'installment', 'income', 'card'));
alter table public.fin_items add column if not exists credit_limit numeric(15,4)
  check (credit_limit is null or credit_limit >= 0);
alter table public.fin_items add column if not exists statement_day smallint
  check (statement_day is null or statement_day between 1 and 31);
alter table public.fin_items add column if not exists min_percent numeric(7,4)
  check (min_percent is null or (min_percent >= 0 and min_percent <= 100));
alter table public.fin_items add column if not exists min_amount numeric(15,4)
  check (min_amount is null or min_amount >= 0);
alter table public.fin_items drop constraint if exists fin_items_card_shape;
alter table public.fin_items add constraint fin_items_card_shape check (
  kind <> 'card' or (frequency = 'monthly' and end_kind = 'never'));

create table if not exists public.fin_card_statements (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.fin_items(id) on delete cascade,
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  statement_on date not null,
  due_on date not null,
  balance numeric(15,4) not null check (balance >= 0),
  minimum_due numeric(15,4) not null check (minimum_due >= 0),
  charges numeric(15,4) not null default 0 check (charges >= 0),
  reverses_id uuid references public.fin_card_statements(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint fin_card_statements_owner check (private_space_id = created_by),
  constraint fin_card_statements_dates check (due_on >= statement_on),
  constraint fin_card_statements_minimum check (minimum_due <= balance)
);
create index if not exists fin_card_statements_item_idx on public.fin_card_statements(item_id, statement_on);

create table if not exists public.fin_card_payments (
  id uuid primary key default gen_random_uuid(),
  statement_id uuid not null references public.fin_card_statements(id) on delete cascade,
  item_id uuid not null references public.fin_items(id) on delete cascade,
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  paid_on date not null,
  amount numeric(15,4) not null check (amount > 0),
  to_charges numeric(15,4) check (to_charges is null or (to_charges >= 0)),
  reverses_id uuid references public.fin_card_payments(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint fin_card_payments_owner check (private_space_id = created_by),
  constraint fin_card_payments_charges_fit check (to_charges is null or to_charges <= amount)
);
create index if not exists fin_card_payments_statement_idx on public.fin_card_payments(statement_id);

-- ---------------------------------------------------------------- 2. savings goals
create table if not exists public.fin_goals (
  id uuid primary key default gen_random_uuid(),
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  target_amount numeric(15,4) not null check (target_amount > 0),
  target_on date,
  shared_with_partner boolean not null default false,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fin_goals_owner check (private_space_id = created_by)
);
create index if not exists fin_goals_owner_idx on public.fin_goals(private_space_id) where archived_at is null;

-- Each person's own portion (A6), in their own storage, insert-only; a
-- mistake is undone with a reversing entry.
create table if not exists public.fin_goal_contributions (
  id uuid primary key default gen_random_uuid(),
  goal_id uuid not null references public.fin_goals(id) on delete cascade,
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  goal_title_snapshot text not null check (char_length(goal_title_snapshot) between 1 and 120),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  amount numeric(15,4) not null check (amount > 0),
  on_date date not null,
  reverses_id uuid references public.fin_goal_contributions(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint fin_goal_contributions_owner check (private_space_id = created_by)
);
create index if not exists fin_goal_contributions_goal_idx on public.fin_goal_contributions(goal_id);
create index if not exists fin_goal_contributions_owner_idx on public.fin_goal_contributions(private_space_id);

create or replace function private.fin_can_see_goal(p_goal uuid)
returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from public.fin_goals g where g.id = p_goal and (
    g.created_by = (select auth.uid())
    or (g.shared_with_partner and g.archived_at is null and private.qa_is_current_partner(g.created_by))));
$f$;
create or replace function private.fin_owns_goal_contribution(p_id uuid)
returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from public.fin_goal_contributions c where c.id = p_id and c.created_by = (select auth.uid()));
$f$;
revoke all on function private.fin_can_see_goal(uuid) from public, anon;
revoke all on function private.fin_owns_goal_contribution(uuid) from public, anon;
grant execute on function private.fin_can_see_goal(uuid) to authenticated;
grant execute on function private.fin_owns_goal_contribution(uuid) to authenticated;

-- ---------------------------------------------------------------- 3. gap fixes
-- Corrections for the partner's own share payments (as for owners, A9).
create table if not exists public.fin_share_corrections (
  id uuid primary key default gen_random_uuid(),
  share_payment_id uuid not null references public.fin_share_payments(id) on delete cascade,
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  status text not null check (status in ('done', 'not_done', 'partial')),
  actual_amount numeric(15,4) check (actual_amount is null or actual_amount >= 0),
  reason text not null default '' check (char_length(reason) <= 500),
  created_at timestamptz not null default now(),
  constraint fin_share_corrections_owner check (private_space_id = created_by),
  constraint fin_share_corrections_partial_amount check (status <> 'partial' or actual_amount is not null)
);
create index if not exists fin_share_corrections_payment_idx on public.fin_share_corrections(share_payment_id);

-- Account balance as last checked by the owner (A16, optional).
alter table public.fin_accounts add column if not exists balance numeric(15,4);
alter table public.fin_accounts add column if not exists balance_on date;

-- Daily rates of past days: for each requested day, the stored rates of that
-- day or the nearest earlier one (a confirmed record is converted with the rate
-- of its own day, A9). At most 400 days per call.
create or replace function public.fin_rates_on(p_days date[])
returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_object_agg(d::text, r.rates), '{}'::jsonb)
  from (select distinct d from unnest(p_days[1:400]) d) days
  cross join lateral (select x.rates from public.fin_fx_rates x where x.day <= days.d order by x.day desc limit 1) r;
$f$;
revoke all on function public.fin_rates_on(date[]) from public, anon;
grant execute on function public.fin_rates_on(date[]) to authenticated;

-- A partner's reminder for their share of a shared bill: personal, pointing at
-- the share (the permission). Same function as 0326 plus this branch.
alter table public.reminders drop constraint if exists reminders_source_kind_check;
alter table public.reminders add constraint reminders_source_kind_check
  check (source_kind = any (array['task','calendar','occasion','activity','trip','note','finance','finance_share']));

create or replace function private.reminder_validate_source()
returns trigger language plpgsql security definer set search_path to '' as $function$
declare allowed boolean:=false;
begin
 if new.source_kind is null then return new; end if;
 if new.private_space_id is not null then
   if new.private_space_id is distinct from new.created_by then
     raise exception 'Personal reminder owner mismatch' using errcode='42501';
   end if;
   if new.source_kind='task' then
    select exists(select 1 from public.tasks t where t.id=new.source_id
      and t.private_space_id=new.private_space_id and t.created_by=new.created_by
      and t.space_id is null and t.migrated_to_list is null) into allowed;
   elsif new.source_kind='calendar' then
    select exists(select 1 from public.space_events e where e.id=new.source_id
      and e.private_space_id=new.private_space_id and e.created_by=new.created_by
      and e.space_id is null and e.archived_at is null) into allowed;
   elsif new.source_kind='occasion' then
    select exists(select 1 from public.occasion_plans o where o.id=new.source_id
      and o.private_space_id=new.private_space_id and o.created_by=new.created_by
      and o.space_id is null and o.archived_at is null) into allowed;
   elsif new.source_kind='activity' then
    select exists(select 1 from public.activities a where a.id=new.source_id
      and a.private_space_id=new.private_space_id and a.created_by=new.created_by
      and a.space_id is null and a.archived_at is null) into allowed;
   elsif new.source_kind='trip' then
    select exists(select 1 from public.shared_trips t where t.id=new.source_id
      and t.private_space_id=new.private_space_id and t.created_by=new.created_by
      and t.space_id is null and t.archived_at is null) into allowed;
   elsif new.source_kind='note' then
    select exists(select 1 from public.notes n where n.id=new.source_id
      and n.private_space_id=new.private_space_id and n.created_by=new.created_by
      and n.space_id is null and n.archived_at is null) into allowed;
   elsif new.source_kind='finance' then
    select exists(select 1 from public.fin_items f where f.id=new.source_id
      and f.private_space_id=new.private_space_id and f.created_by=new.created_by
      and f.archived_at is null) into allowed;
   elsif new.source_kind='finance_share' then
    select exists(select 1 from public.fin_item_permissions p where p.id=new.source_id
      and p.grantee_id=new.created_by and p.accepted_at is not null and p.revoked_at is null) into allowed;
   end if;
   if not allowed then
     raise exception 'A personal reminder can only link to your own personal items'
       using errcode='42501';
   end if;
   return new;
 end if;
 if new.source_kind='task' then
  select exists(select 1 from public.tasks t
   where t.id=new.source_id and t.space_id=new.space_id and t.migrated_to_list is null
    and (t.visibility='shared' or (new.visibility='private' and t.created_by=new.created_by))) into allowed;
 elsif new.source_kind='calendar' then
  select exists(select 1 from public.space_events e
   where e.id=new.source_id and e.space_id=new.space_id and e.archived_at is null
    and (e.visibility='shared' or (new.visibility='private' and e.created_by=new.created_by))) into allowed;
 elsif new.source_kind='occasion' then
  select exists(select 1 from public.occasion_plans o
   where o.id=new.source_id and o.space_id=new.space_id and o.archived_at is null
    and (o.visibility='shared' or (new.visibility='private' and o.created_by=new.created_by))) into allowed;
 elsif new.source_kind='activity' then
  select exists(select 1 from public.activities a
   where a.id=new.source_id and a.space_id=new.space_id and a.archived_at is null
    and (a.visibility='shared' or (new.visibility='private' and a.created_by=new.created_by))) into allowed;
 elsif new.source_kind='trip' then
  select exists(select 1 from public.shared_trips t
   where t.id=new.source_id and t.space_id=new.space_id and t.archived_at is null
    and (t.visibility='shared' or (new.visibility='private' and t.created_by=new.created_by))) into allowed;
 elsif new.source_kind='note' then
  select exists(select 1 from public.notes n
   where n.id=new.source_id and n.space_id=new.space_id and n.archived_at is null
    and (n.visibility='shared' or (new.visibility='private' and n.created_by=new.created_by))) into allowed;
 elsif new.source_kind in ('finance','finance_share') then
  raise exception 'Finance reminders are personal' using errcode='42501';
 end if;
 if not allowed then
  raise exception 'Linked item unavailable or not visible to reminder recipients';
 end if;
 return new;
end $function$;

-- When a share ends, the partner's share reminder is retired.
create or replace function private.fin_retire_share_reminders()
returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.revoked_at is not null and old.revoked_at is null then
    update public.reminders set archived_at = now()
     where source_kind = 'finance_share' and source_id = new.id and archived_at is null;
  end if;
  return new;
end $f$;
revoke all on function private.fin_retire_share_reminders() from public, anon, authenticated;
drop trigger if exists fin_retire_share_reminders on public.fin_item_permissions;
create trigger fin_retire_share_reminders after update on public.fin_item_permissions
  for each row execute function private.fin_retire_share_reminders();

-- ---------------------------------------------------------------- RLS
alter table public.fin_card_statements enable row level security;
alter table public.fin_card_payments enable row level security;
alter table public.fin_goals enable row level security;
alter table public.fin_goal_contributions enable row level security;
alter table public.fin_share_corrections enable row level security;

drop policy if exists fin_card_statements_read on public.fin_card_statements;
create policy fin_card_statements_read on public.fin_card_statements for select to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_card_statements_insert on public.fin_card_statements;
create policy fin_card_statements_insert on public.fin_card_statements for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and exists (select 1 from public.fin_items i where i.id = item_id and i.kind = 'card' and i.created_by = (select auth.uid())));
drop policy if exists fin_card_payments_read on public.fin_card_payments;
create policy fin_card_payments_read on public.fin_card_payments for select to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_card_payments_insert on public.fin_card_payments;
create policy fin_card_payments_insert on public.fin_card_payments for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and exists (select 1 from public.fin_card_statements s where s.id = statement_id
      and s.item_id = fin_card_payments.item_id and s.created_by = (select auth.uid())));

drop policy if exists fin_goals_read on public.fin_goals;
create policy fin_goals_read on public.fin_goals for select to authenticated
  using (private.fin_can_see_goal(id));
drop policy if exists fin_goals_owner_write on public.fin_goals;
create policy fin_goals_owner_write on public.fin_goals for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_goals_owner_update on public.fin_goals;
create policy fin_goals_owner_update on public.fin_goals for update to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()))
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));

drop policy if exists fin_goal_contributions_read on public.fin_goal_contributions;
create policy fin_goal_contributions_read on public.fin_goal_contributions for select to authenticated
  using ((private_space_id = (select auth.uid()) and created_by = (select auth.uid()))
    or private.fin_can_see_goal(goal_id));
drop policy if exists fin_goal_contributions_insert on public.fin_goal_contributions;
create policy fin_goal_contributions_insert on public.fin_goal_contributions for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and private.fin_can_see_goal(goal_id)
    and (reverses_id is null or private.fin_owns_goal_contribution(reverses_id)));

drop policy if exists fin_share_corrections_read on public.fin_share_corrections;
create policy fin_share_corrections_read on public.fin_share_corrections for select to authenticated
  using ((private_space_id = (select auth.uid()) and created_by = (select auth.uid()))
    or exists (select 1 from public.fin_share_payments sp join public.fin_item_permissions p on p.id = sp.permission_id
      where sp.id = share_payment_id and p.owner_id = (select auth.uid()) and private.fin_share_is_active(p.id)));
drop policy if exists fin_share_corrections_insert on public.fin_share_corrections;
create policy fin_share_corrections_insert on public.fin_share_corrections for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and exists (select 1 from public.fin_share_payments sp where sp.id = share_payment_id and sp.created_by = (select auth.uid())));

grant select, insert on public.fin_card_statements, public.fin_card_payments,
  public.fin_goal_contributions, public.fin_share_corrections to authenticated;
grant select, insert, update on public.fin_goals to authenticated;
revoke all on public.fin_card_statements, public.fin_card_payments, public.fin_goals,
  public.fin_goal_contributions, public.fin_share_corrections from anon;

drop trigger if exists fin_goals_keep_owner on public.fin_goals;
create trigger fin_goals_keep_owner before update on public.fin_goals
  for each row execute function private.fin_keep_owner();

do $fence$
declare t text;
begin
  foreach t in array array['fin_card_statements','fin_card_payments','fin_goals','fin_goal_contributions','fin_share_corrections'] loop
    execute format('drop trigger if exists qa_finalization_write_fence on public.%I', t);
    execute format('create trigger qa_finalization_write_fence before insert or update or delete on public.%I
      for each row execute function private.qa_reject_finalizing_user_writes()', t);
  end loop;
end $fence$;
