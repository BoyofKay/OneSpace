-- 0328 (28 Nov 2026, D116, D119–D121, D127, D135+): OneSpace Finances, iteration 2.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- * Income sources are fin_items of kind 'income' (A7): the same schedule
--   rules as bills, one confirmation per expected pay in fin_payments
--   (received / partly / not received), immutable like every confirmation (A9).
-- * Budgets (A10) per category, per item and one optional overall budget;
--   alerts at 70/80/90/100 % and exceeded, sent once per level and month.
-- * Spending totals (A12): a "spent so far" total per category and month,
--   insert-only; the latest one counts.
-- * Reserved funds (A11): earmarks per pay toward a target. No money moves.
-- * Settings: the optional month-end prompt (and, from iteration 3, the
--   lock-screen and biometric settings).
-- All owner-only, in personal storage (private_space_id = owner).

-- ---------------------------------------------------------------- income items
alter table public.fin_items drop constraint if exists fin_items_kind_check;
alter table public.fin_items add constraint fin_items_kind_check check (kind in ('bill', 'installment', 'income'));

-- A combined payment (A17) pays bills and plans, never income.
create or replace function public.fin_record_combined_payment(
  p_currency text, p_total numeric, p_paid_on date, p_parts jsonb,
  p_provider uuid default null, p_note text default '')
returns uuid language plpgsql security definer set search_path to '' as $f$
declare
  me uuid := auth.uid();
  combined uuid;
  part jsonb;
  sum_parts numeric(15,4) := 0;
  amt numeric(15,4);
  expected numeric(15,4);
begin
  if me is null then raise exception 'Sign in first' using errcode = '42501'; end if;
  if private.qa_is_account_in_finalization(me) then
    raise exception 'Account finalization has started; content changes are disabled' using errcode = '42501';
  end if;
  if p_total is null or p_total <= 0 then raise exception 'The total must be more than zero'; end if;
  if jsonb_typeof(p_parts) <> 'array' or jsonb_array_length(p_parts) = 0 then
    raise exception 'Choose at least one plan';
  end if;
  if p_provider is not null and not exists (select 1 from public.fin_providers
      where id = p_provider and created_by = me) then
    raise exception 'Unknown provider' using errcode = '42501';
  end if;
  for part in select * from jsonb_array_elements(p_parts) loop
    amt := (part->>'amount')::numeric(15,4);
    if amt is null or amt <= 0 then raise exception 'Each part must be more than zero'; end if;
    if not exists (select 1 from public.fin_items i where i.id = (part->>'item_id')::uuid
        and i.created_by = me and i.private_space_id = me and i.currency = upper(p_currency)
        and i.kind <> 'income') then
      raise exception 'A plan is not yours or uses another currency' using errcode = '42501';
    end if;
    sum_parts := sum_parts + amt;
  end loop;
  if sum_parts <> p_total then raise exception 'The parts must add up to the total'; end if;
  if (select count(distinct (e->>'item_id') || '#' || (e->>'occurrence_no')) from jsonb_array_elements(p_parts) e)
     <> jsonb_array_length(p_parts) then
    raise exception 'A payment is listed twice';
  end if;

  insert into public.fin_combined_payments(private_space_id, created_by, provider_id, currency, total_amount, paid_on, note)
    values (me, me, p_provider, upper(p_currency), p_total, p_paid_on, coalesce(left(p_note, 500), ''))
    returning id into combined;
  for part in select * from jsonb_array_elements(p_parts) loop
    amt := (part->>'amount')::numeric(15,4);
    expected := (part->>'expected_amount')::numeric(15,4);
    insert into public.fin_payments(item_id, private_space_id, created_by, occurrence_no, due_on, currency,
        expected_amount, status, actual_amount, paid_on, combined_id)
      values ((part->>'item_id')::uuid, me, me, (part->>'occurrence_no')::int, (part->>'due_on')::date,
        upper(p_currency), expected,
        case when amt >= coalesce(part->>'remaining', part->>'expected_amount')::numeric then 'done' else 'partial' end,
        amt, p_paid_on, combined);
  end loop;
  return combined;
end $f$;
revoke all on function public.fin_record_combined_payment(text, numeric, date, jsonb, uuid, text) from public, anon;
grant execute on function public.fin_record_combined_payment(text, numeric, date, jsonb, uuid, text) to authenticated;

-- ---------------------------------------------------------------- budgets (A10)
create table if not exists public.fin_budgets (
  id uuid primary key default gen_random_uuid(),
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  scope text not null check (scope in ('overall', 'category', 'item')),
  category_id uuid references public.fin_categories(id) on delete cascade,
  item_id uuid references public.fin_items(id) on delete cascade,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  amount numeric(15,4) not null check (amount > 0),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fin_budgets_owner check (private_space_id = created_by),
  constraint fin_budgets_scope_shape check (
    (scope = 'overall' and category_id is null and item_id is null) or
    (scope = 'category' and category_id is not null and item_id is null) or
    (scope = 'item' and item_id is not null and category_id is null))
);
create index if not exists fin_budgets_owner_idx on public.fin_budgets(private_space_id) where archived_at is null;
create unique index if not exists fin_budgets_one_overall on public.fin_budgets(private_space_id, currency)
  where scope = 'overall' and archived_at is null;
create unique index if not exists fin_budgets_one_per_category on public.fin_budgets(category_id, currency)
  where scope = 'category' and archived_at is null;
create unique index if not exists fin_budgets_one_per_item on public.fin_budgets(item_id)
  where scope = 'item' and archived_at is null;

-- One row per budget, month and level, so each alert is sent once (A10).
-- budget_key is the budget id, or 'bill:<item id>' for a budget-controlled bill.
create table if not exists public.fin_budget_alerts (
  id uuid primary key default gen_random_uuid(),
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  budget_key text not null check (budget_key ~ '^(bill:)?[0-9a-f-]{36}$'),
  month date not null check (extract(day from month) = 1),
  level smallint not null check (level in (70, 80, 90, 100, 101)),
  created_at timestamptz not null default now(),
  constraint fin_budget_alerts_owner check (private_space_id = created_by),
  constraint fin_budget_alerts_once unique (private_space_id, budget_key, month, level)
);

-- ---------------------------------------------------------------- spending totals (A12)
create table if not exists public.fin_spending_totals (
  id uuid primary key default gen_random_uuid(),
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  category_id uuid not null references public.fin_categories(id) on delete cascade,
  month date not null check (extract(day from month) = 1),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  amount numeric(15,4) not null check (amount >= 0),
  note text not null default '' check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  constraint fin_spending_totals_owner check (private_space_id = created_by)
);
create index if not exists fin_spending_totals_month_idx on public.fin_spending_totals(private_space_id, month);

-- ---------------------------------------------------------------- reserved funds (A11)
create table if not exists public.fin_reserves (
  id uuid primary key default gen_random_uuid(),
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  target_amount numeric(15,4) not null check (target_amount > 0),
  per_pay_amount numeric(15,4) not null check (per_pay_amount > 0),
  start_on date not null,
  needed_on date,
  source_item_id uuid references public.fin_items(id) on delete set null,
  for_item_id uuid references public.fin_items(id) on delete set null,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fin_reserves_owner check (private_space_id = created_by)
);
create index if not exists fin_reserves_owner_idx on public.fin_reserves(private_space_id) where archived_at is null;

-- ---------------------------------------------------------------- settings
create table if not exists public.fin_settings (
  owner_id uuid primary key references public.user_private_spaces(owner_id) on delete cascade,
  month_end_prompt boolean not null default false,
  amounts_on_lock_screen boolean not null default false, -- A19, iteration 3 (amounts hidden by default)
  biometric_lock boolean not null default false,         -- A20, iteration 3
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------- RLS
alter table public.fin_budgets enable row level security;
alter table public.fin_budget_alerts enable row level security;
alter table public.fin_spending_totals enable row level security;
alter table public.fin_reserves enable row level security;
alter table public.fin_settings enable row level security;

drop policy if exists fin_budgets_owner on public.fin_budgets;
create policy fin_budgets_owner on public.fin_budgets for all to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()))
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and (category_id is null or exists (select 1 from public.fin_categories c
      where c.id = category_id and c.created_by = (select auth.uid())))
    and (item_id is null or private.fin_owns_item(item_id)));

drop policy if exists fin_budget_alerts_owner_read on public.fin_budget_alerts;
create policy fin_budget_alerts_owner_read on public.fin_budget_alerts for select to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_budget_alerts_owner_insert on public.fin_budget_alerts;
create policy fin_budget_alerts_owner_insert on public.fin_budget_alerts for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));

drop policy if exists fin_spending_totals_owner_read on public.fin_spending_totals;
create policy fin_spending_totals_owner_read on public.fin_spending_totals for select to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_spending_totals_owner_insert on public.fin_spending_totals;
create policy fin_spending_totals_owner_insert on public.fin_spending_totals for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and exists (select 1 from public.fin_categories c where c.id = category_id and c.created_by = (select auth.uid())));

drop policy if exists fin_reserves_owner on public.fin_reserves;
create policy fin_reserves_owner on public.fin_reserves for all to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()))
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and (source_item_id is null or private.fin_owns_item(source_item_id))
    and (for_item_id is null or private.fin_owns_item(for_item_id)));

drop policy if exists fin_settings_owner on public.fin_settings;
create policy fin_settings_owner on public.fin_settings for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

grant select, insert, update, delete on public.fin_budgets to authenticated;
grant select, insert on public.fin_budget_alerts to authenticated;
grant select, insert on public.fin_spending_totals to authenticated;
grant select, insert, update, delete on public.fin_reserves to authenticated;
grant select, insert, update on public.fin_settings to authenticated;
revoke all on public.fin_budgets, public.fin_budget_alerts, public.fin_spending_totals,
  public.fin_reserves, public.fin_settings from anon;

-- ---------------------------------------------------------------- triggers
drop trigger if exists fin_budgets_keep_owner on public.fin_budgets;
create trigger fin_budgets_keep_owner before update on public.fin_budgets
  for each row execute function private.fin_keep_owner();
drop trigger if exists fin_reserves_keep_owner on public.fin_reserves;
create trigger fin_reserves_keep_owner before update on public.fin_reserves
  for each row execute function private.fin_keep_owner();

-- A budget's scope and target never change after creation (change = a new budget).
create or replace function private.fin_budget_keep_scope()
returns trigger language plpgsql security invoker set search_path to '' as $f$
begin
  new.scope := old.scope; new.category_id := old.category_id; new.item_id := old.item_id;
  return new;
end $f$;
revoke all on function private.fin_budget_keep_scope() from public, anon, authenticated;
drop trigger if exists fin_budget_keep_scope on public.fin_budgets;
create trigger fin_budget_keep_scope before update on public.fin_budgets
  for each row execute function private.fin_budget_keep_scope();

create or replace function private.fin_settings_touch()
returns trigger language plpgsql security invoker set search_path to '' as $f$
begin
  new.owner_id := old.owner_id; new.updated_at := now();
  return new;
end $f$;
revoke all on function private.fin_settings_touch() from public, anon, authenticated;
drop trigger if exists fin_settings_touch on public.fin_settings;
create trigger fin_settings_touch before update on public.fin_settings
  for each row execute function private.fin_settings_touch();

do $fence$
declare t text;
begin
  foreach t in array array['fin_budgets','fin_budget_alerts','fin_spending_totals','fin_reserves','fin_settings'] loop
    execute format('drop trigger if exists qa_finalization_write_fence on public.%I', t);
    execute format('create trigger qa_finalization_write_fence before insert or update or delete on public.%I
      for each row execute function private.qa_reject_finalizing_user_writes()', t);
  end loop;
end $fence$;
