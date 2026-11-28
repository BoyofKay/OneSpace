-- 0336 (28 Nov 2026, D141): Finances audit — integrity, security and performance.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- 1. Table grants: signed-in people keep only the commands the app uses.
--    TRUNCATE bypasses row security, so nobody but the owner role has it;
--    insert-only records (payments, corrections, transfers, card entries,
--    goal entries, share records, alerts, totals, rates) take no UPDATE or
--    DELETE; nothing but an unconfirmed item can be deleted (everything else
--    is archived).
-- 2. A cancellation (reversal) cancels one entry once, points at an entry of
--    the same person that is not itself a cancellation, and repeats its
--    amount, currency and target (a double tap could otherwise store two).
-- 3. An item can only be deleted when nothing was recorded on it: no
--    payments, no card statements, and no share records of the partner
--    (deleting it removed the partner's own records before).
-- 4. Share terms (role, amount, percent, snapshots) are fixed once sent; a
--    change is a new request the partner accepts again.
-- 5. "Paid before tracking" cannot cover a payment that was confirmed.
-- 6. The partner sees a shared item's payments with the owner's corrections
--    applied (they saw the original status before), and not the owner's
--    account id.
-- 7. Indexes for the owner filter the app uses on every load and for the
--    remaining foreign keys.

-- ---------------------------------------------------------------- 1. grants
do $g$
declare t text;
begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind = 'r' and c.relname like 'fin\_%' loop
    execute format('revoke truncate, trigger, references on public.%I from anon, authenticated', t);
    execute format('revoke all on public.%I from anon', t);
    if t <> 'fin_items' then
      execute format('revoke delete on public.%I from authenticated', t);
    end if;
  end loop;
  foreach t in array array['fin_payments', 'fin_payment_corrections', 'fin_combined_payments', 'fin_budget_alerts',
      'fin_spending_totals', 'fin_transfers', 'fin_share_payments', 'fin_share_corrections', 'fin_card_statements',
      'fin_card_payments', 'fin_goal_contributions'] loop
    execute format('revoke update on public.%I from authenticated', t);
  end loop;
  revoke insert, update on public.fin_fx_rates from authenticated;
end $g$;

-- ---------------------------------------------------------------- 2. reversals
create unique index if not exists fin_transfers_reversed_once on public.fin_transfers (reverses_id) where reverses_id is not null;
create unique index if not exists fin_card_payments_reversed_once on public.fin_card_payments (reverses_id) where reverses_id is not null;
create unique index if not exists fin_card_statements_reversed_once on public.fin_card_statements (reverses_id) where reverses_id is not null;
create unique index if not exists fin_goal_contributions_reversed_once on public.fin_goal_contributions (reverses_id) where reverses_id is not null;

create or replace function private.fin_reversal_check()
returns trigger language plpgsql security definer set search_path = '' as $$
declare o record;
begin
  if new.reverses_id is null then return new; end if;
  if tg_table_name = 'fin_transfers' then
    select created_by, reverses_id, kind, from_currency, from_amount into o from public.fin_transfers where id = new.reverses_id;
    if found and (o.kind is distinct from new.kind or o.from_currency is distinct from new.from_currency
        or o.from_amount is distinct from new.from_amount) then
      raise exception 'A cancellation must repeat the entry it cancels' using errcode = '23514';
    end if;
  elsif tg_table_name = 'fin_card_payments' then
    select created_by, reverses_id, statement_id, item_id, amount into o from public.fin_card_payments where id = new.reverses_id;
    if found and (o.statement_id is distinct from new.statement_id or o.item_id is distinct from new.item_id
        or o.amount is distinct from new.amount) then
      raise exception 'A cancellation must repeat the entry it cancels' using errcode = '23514';
    end if;
  elsif tg_table_name = 'fin_card_statements' then
    select created_by, reverses_id, item_id into o from public.fin_card_statements where id = new.reverses_id;
    if found and o.item_id is distinct from new.item_id then
      raise exception 'A cancellation must repeat the entry it cancels' using errcode = '23514';
    end if;
  elsif tg_table_name = 'fin_goal_contributions' then
    select created_by, reverses_id, goal_id, currency, amount into o from public.fin_goal_contributions where id = new.reverses_id;
    if found and (o.goal_id is distinct from new.goal_id or o.currency is distinct from new.currency
        or o.amount is distinct from new.amount) then
      raise exception 'A cancellation must repeat the entry it cancels' using errcode = '23514';
    end if;
  end if;
  if not found then
    raise exception 'Only your own entries can be cancelled' using errcode = '42501';
  end if;
  if o.created_by is distinct from new.created_by then
    raise exception 'Only your own entries can be cancelled' using errcode = '42501';
  end if;
  if o.reverses_id is not null then
    raise exception 'A cancellation cannot be cancelled' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function private.fin_reversal_check() from public, anon, authenticated;

drop trigger if exists fin_reversal_check on public.fin_transfers;
create trigger fin_reversal_check before insert on public.fin_transfers for each row execute function private.fin_reversal_check();
drop trigger if exists fin_reversal_check on public.fin_card_payments;
create trigger fin_reversal_check before insert on public.fin_card_payments for each row execute function private.fin_reversal_check();
drop trigger if exists fin_reversal_check on public.fin_card_statements;
create trigger fin_reversal_check before insert on public.fin_card_statements for each row execute function private.fin_reversal_check();
drop trigger if exists fin_reversal_check on public.fin_goal_contributions;
create trigger fin_reversal_check before insert on public.fin_goal_contributions for each row execute function private.fin_reversal_check();

-- ---------------------------------------------------------------- 3. delete only when nothing is recorded
create or replace function private.fin_item_has_records(p_item uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.fin_payments where item_id = p_item)
      or exists (select 1 from public.fin_card_statements where item_id = p_item)
      or exists (select 1 from public.fin_card_payments where item_id = p_item)
      or exists (select 1 from public.fin_share_payments s join public.fin_item_permissions p on p.id = s.permission_id
                  where p.item_id = p_item);
$$;
revoke all on function private.fin_item_has_records(uuid) from public, anon;
grant execute on function private.fin_item_has_records(uuid) to authenticated;

drop policy if exists fin_items_owner_delete on public.fin_items;
create policy fin_items_owner_delete on public.fin_items for delete to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
         and not private.fin_item_has_records(id));

-- ---------------------------------------------------------------- 4. share terms fixed once sent
create or replace function private.fin_permission_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.item_id := old.item_id; new.owner_id := old.owner_id; new.grantee_id := old.grantee_id;
    new.created_at := old.created_at; new.accepted_at := old.accepted_at;
    new.share_role := old.share_role; new.share_amount := old.share_amount; new.share_percent := old.share_percent;
    new.title_snapshot := old.title_snapshot; new.currency_snapshot := old.currency_snapshot;
    if old.revoked_at is not null then new.revoked_at := old.revoked_at; end if;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------- 5. paid before tracking
create or replace function private.fin_item_schedule_lock()
returns trigger language plpgsql security definer set search_path = '' as $$
declare first_no integer; last_no integer; last_due date;
begin
  select min(occurrence_no), max(occurrence_no), max(due_on) into first_no, last_no, last_due
    from public.fin_payments where item_id = new.id;
  if last_no is null then return new; end if;
  if new.first_due_on is distinct from old.first_due_on
     or new.frequency is distinct from old.frequency
     or new.interval_months is distinct from old.interval_months
     or new.due_day is distinct from old.due_day
     or new.second_due_day is distinct from old.second_due_day
     or new.currency is distinct from old.currency then
    raise exception 'The schedule and currency are locked because payments are confirmed' using errcode = '23514';
  end if;
  if new.end_kind = 'count' and new.payment_count < last_no then
    raise exception 'Payment % is already confirmed; the plan cannot end before it', last_no using errcode = '23514';
  end if;
  if new.end_kind = 'date' and new.end_on < last_due then
    raise exception 'A payment on % is already confirmed; the plan cannot end before it', last_due using errcode = '23514';
  end if;
  if new.paid_before_count >= first_no and new.paid_before_count is distinct from old.paid_before_count then
    raise exception 'Payment % is confirmed in OneSpace, so it cannot count as paid before tracking', first_no
      using errcode = '23514';
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------- 6. what the partner sees
create or replace function public.fin_shared_with_me()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'permission', jsonb_build_object('id', p.id, 'share_role', p.share_role, 'share_amount', p.share_amount::text,
        'share_percent', p.share_percent::text, 'accepted_at', p.accepted_at, 'revoked_at', p.revoked_at,
        'title_snapshot', p.title_snapshot, 'currency_snapshot', p.currency_snapshot, 'owner_id', p.owner_id,
        'created_at', p.created_at),
      'item', case when p.accepted_at is not null and p.revoked_at is null and private.qa_is_current_partner(p.owner_id)
        then (select to_jsonb(i) - 'notes' - 'private_space_id' - 'payment_link' - 'into_account_id'
              || jsonb_build_object('amount', i.amount::text, 'change_amount', i.change_amount::text,
                   'change_percent', i.change_percent::text, 'balloon_amount', i.balloon_amount::text)
              from public.fin_items i where i.id = p.item_id) end,
      'payments', case when p.accepted_at is not null and p.revoked_at is null and private.qa_is_current_partner(p.owner_id)
        then (select coalesce(jsonb_agg(jsonb_build_object('occurrence_no', y.occurrence_no, 'due_on', y.due_on,
                'expected_amount', y.expected_amount::text, 'status', e.st,
                'actual_amount', case when e.st = 'partial' then private.fin_effective_paid(y.id)::text
                                      when e.st = 'done' then private.fin_effective_paid(y.id)::text end)), '[]'::jsonb)
              from public.fin_payments y
              cross join lateral (select private.fin_effective_status(y.id) st) e
              where y.item_id = p.item_id) end
    ) order by p.created_at desc), '[]'::jsonb)
  from public.fin_item_permissions p
  where p.grantee_id = (select auth.uid())
    and (p.revoked_at is null or p.accepted_at is not null);
$$;

-- ---------------------------------------------------------------- 7. indexes
create index if not exists fin_items_owner_idx on public.fin_items (created_by);
create index if not exists fin_accounts_owner_idx on public.fin_accounts (created_by);
create index if not exists fin_budgets_owner_idx on public.fin_budgets (created_by);
create index if not exists fin_budget_alerts_owner_idx on public.fin_budget_alerts (created_by);
create index if not exists fin_categories_owner_idx on public.fin_categories (created_by);
create index if not exists fin_providers_owner_idx on public.fin_providers (created_by);
create index if not exists fin_reserves_owner_idx on public.fin_reserves (created_by);
create index if not exists fin_transfers_owner_idx on public.fin_transfers (created_by, on_date);
create index if not exists fin_spending_totals_owner_idx on public.fin_spending_totals (created_by, month);
create index if not exists fin_spending_totals_category_idx on public.fin_spending_totals (category_id);
create index if not exists fin_card_statements_owner_idx on public.fin_card_statements (created_by);
create index if not exists fin_card_payments_owner_idx on public.fin_card_payments (created_by);
create index if not exists fin_card_payments_item_idx on public.fin_card_payments (item_id);
create index if not exists fin_payments_created_by_idx on public.fin_payments (created_by);
create index if not exists fin_corrections_created_by_idx on public.fin_payment_corrections (created_by);
create index if not exists fin_combined_created_by_idx on public.fin_combined_payments (created_by);
create index if not exists fin_combined_provider_idx on public.fin_combined_payments (provider_id);
create index if not exists fin_share_payments_created_by_idx on public.fin_share_payments (created_by);
create index if not exists fin_share_corrections_created_by_idx on public.fin_share_corrections (created_by);
create index if not exists fin_goals_created_by_idx on public.fin_goals (created_by);
create index if not exists fin_goal_contributions_created_by_idx on public.fin_goal_contributions (created_by);
create index if not exists fin_item_permissions_owner_idx on public.fin_item_permissions (owner_id);
create index if not exists fin_reserves_for_item_idx on public.fin_reserves (for_item_id);
create index if not exists fin_reserves_source_item_idx on public.fin_reserves (source_item_id);
create index if not exists fin_transfers_from_account_idx on public.fin_transfers (from_account_id);
create index if not exists fin_transfers_to_account_idx on public.fin_transfers (to_account_id);
create index if not exists fin_transfers_support_item_idx on public.fin_transfers (support_item_id);
