-- 0330 (28 Nov 2026, D122, D123, D112–D114, D128, D129, D137+): OneSpace Finances, iteration 3.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- 1. Exchange rates (A13): once a day the database fetches the free CC0 rates
--    of fawazahmed0/exchange-api (jsDelivr, fallback currency-api.pages.dev;
--    200+ currencies, no key, no rate limit, no attribution required — checked
--    28 Nov 2026) and keeps one row per day. Phones read the stored rates and
--    never call a third party. Old days are kept, so a confirmed record is
--    always converted with the rate of its own day (A9: rate changes never
--    alter confirmed records).
-- 2. Accounts and wallets (A16, optional) and transfers (A14): moving your own
--    money (only the fee is spending; optional bank rate) and support to
--    someone else (planned like a recurring bill: fin_items.support_to).
-- 3. Sharing (A3–A5): the owner shares one item with their current partner
--    as view / split / joint; the partner must accept; the partner owns their
--    share payments (fin_share_payments, their own storage) and keeps them
--    after a separation, when sharing simply stops.
-- 4. A partner notification when an item is shared (no amounts, A19).

-- ---------------------------------------------------------------- 1. exchange rates
create table if not exists public.fin_fx_rates (
  day date primary key,
  base text not null default 'USD' check (base = 'USD'),
  rates jsonb not null check (jsonb_typeof(rates) = 'object'),
  source text not null,
  fetched_at timestamptz not null default now()
);
alter table public.fin_fx_rates enable row level security;
drop policy if exists fin_fx_rates_read on public.fin_fx_rates;
create policy fin_fx_rates_read on public.fin_fx_rates for select to authenticated using (true);
revoke all on public.fin_fx_rates from anon;
grant select on public.fin_fx_rates to authenticated;

create table if not exists private.fin_fx_requests (
  id bigint primary key,           -- pg_net request id
  url text not null,
  requested_at timestamptz not null default now(),
  processed_at timestamptz,
  ok boolean
);

create or replace function private.fin_fx_request(p_fallback boolean default false)
returns bigint language plpgsql security definer set search_path to '' as $f$
declare u text; rid bigint;
begin
  u := case when p_fallback
    then 'https://latest.currency-api.pages.dev/v1/currencies/usd.min.json'
    else 'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json' end;
  rid := net.http_get(u, timeout_milliseconds := 20000);
  insert into private.fin_fx_requests(id, url) values (rid, u) on conflict (id) do nothing;
  return rid;
end $f$;

-- Reads finished requests, stores the day's rates (3-letter codes, positive
-- numbers only), tries the fallback host after a failure, and asks again when
-- the newest rates are more than 30 hours old. Safe to run often.
create or replace function private.fin_fx_collect()
returns text language plpgsql security definer set search_path to '' as $f$
declare r record; resp record; body jsonb; day date; clean jsonb; stored int := 0;
begin
  for r in select * from private.fin_fx_requests where processed_at is null order by requested_at loop
    select status_code, content, timed_out, error_msg into resp from net._http_response where id = r.id;
    if not found then
      if r.requested_at < now() - interval '10 minutes' then
        update private.fin_fx_requests set processed_at = now(), ok = false where id = r.id;
      end if;
      continue;
    end if;
    begin
      body := case when resp.status_code = 200 then resp.content::jsonb else null end;
    exception when others then body := null;
    end;
    if body is not null and jsonb_typeof(body->'usd') = 'object' and (body->>'date') ~ '^\d{4}-\d{2}-\d{2}$' then
      day := (body->>'date')::date;
      select coalesce(jsonb_object_agg(upper(k), v), '{}'::jsonb) into clean
        from jsonb_each_text(body->'usd') as e(k, v)
       where k ~ '^[a-z]{3}$' and v ~ '^[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?$' and v::numeric > 0;
      if (select count(*) from jsonb_object_keys(clean)) >= 100 then
        insert into public.fin_fx_rates(day, rates, source) values (day, clean, r.url)
          on conflict (day) do update set rates = excluded.rates, source = excluded.source, fetched_at = now();
        stored := stored + 1;
        update private.fin_fx_requests set processed_at = now(), ok = true where id = r.id;
        continue;
      end if;
    end if;
    update private.fin_fx_requests set processed_at = now(), ok = false where id = r.id;
    if r.url not like '%pages.dev%' then perform private.fin_fx_request(true); end if;
  end loop;
  if not exists (select 1 from public.fin_fx_rates where fetched_at > now() - interval '30 hours')
     and not exists (select 1 from private.fin_fx_requests where requested_at > now() - interval '1 hour') then
    perform private.fin_fx_request(false);
  end if;
  delete from public.fin_fx_rates where day < current_date - 800;
  delete from private.fin_fx_requests where requested_at < now() - interval '14 days';
  return format('stored %s', stored);
end $f$;
revoke all on function private.fin_fx_request(boolean) from public, anon, authenticated;
revoke all on function private.fin_fx_collect() from public, anon, authenticated;

do $cron$
begin
  perform cron.unschedule(jobid) from cron.job where jobname in ('onespace-fin-fx-request', 'onespace-fin-fx-collect');
  perform cron.schedule('onespace-fin-fx-request', '23 1 * * *', 'select private.fin_fx_request(false);');
  perform cron.schedule('onespace-fin-fx-collect', '*/15 * * * *', 'select private.fin_fx_collect();');
end $cron$;

-- ---------------------------------------------------------------- 2. accounts and transfers
create table if not exists public.fin_accounts (
  id uuid primary key default gen_random_uuid(),
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  kind text not null default 'bank' check (kind in ('bank', 'cash', 'wallet', 'card', 'other')),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fin_accounts_owner check (private_space_id = created_by)
);
create index if not exists fin_accounts_owner_idx on public.fin_accounts(private_space_id) where archived_at is null;

-- Insert-only (A9). A mistake is undone with a reversing entry (reverses_id).
create table if not exists public.fin_transfers (
  id uuid primary key default gen_random_uuid(),
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind text not null check (kind in ('own', 'support')),
  on_date date not null,
  from_account_id uuid references public.fin_accounts(id) on delete set null,
  to_account_id uuid references public.fin_accounts(id) on delete set null,
  from_currency text not null check (from_currency ~ '^[A-Z]{3}$'),
  from_amount numeric(15,4) not null check (from_amount > 0),
  to_currency text check (to_currency is null or to_currency ~ '^[A-Z]{3}$'),
  to_amount numeric(15,4) check (to_amount is null or to_amount > 0),
  fee_currency text check (fee_currency is null or fee_currency ~ '^[A-Z]{3}$'),
  fee_amount numeric(15,4) check (fee_amount is null or fee_amount >= 0),
  recipient text check (recipient is null or char_length(recipient) <= 80),
  support_item_id uuid references public.fin_items(id) on delete set null,
  reverses_id uuid references public.fin_transfers(id) on delete cascade,
  note text not null default '' check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  constraint fin_transfers_owner check (private_space_id = created_by),
  constraint fin_transfers_fee_pair check ((fee_amount is null) = (fee_currency is null)),
  constraint fin_transfers_to_pair check ((to_amount is null) or (to_currency is not null)),
  constraint fin_transfers_support_has_recipient check (kind <> 'support' or recipient is not null or support_item_id is not null)
);
create index if not exists fin_transfers_owner_idx on public.fin_transfers(private_space_id, on_date);

-- Support to someone else is planned like a recurring bill (A14):
alter table public.fin_items add column if not exists support_to text
  check (support_to is null or char_length(btrim(support_to)) between 1 and 80);
alter table public.fin_items add column if not exists support_partner boolean not null default false;
-- The receiving partner may log it as income; the couple view counts it once.
alter table public.fin_items add column if not exists from_partner_support boolean not null default false;
alter table public.fin_items drop constraint if exists fin_items_support_shape;
alter table public.fin_items add constraint fin_items_support_shape check (
  (support_to is null or kind = 'bill') and (not support_partner or support_to is not null)
  and (not from_partner_support or kind = 'income'));

alter table public.fin_accounts enable row level security;
alter table public.fin_transfers enable row level security;
drop policy if exists fin_accounts_owner on public.fin_accounts;
create policy fin_accounts_owner on public.fin_accounts for all to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()))
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_transfers_owner_read on public.fin_transfers;
create policy fin_transfers_owner_read on public.fin_transfers for select to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_transfers_owner_insert on public.fin_transfers;
create policy fin_transfers_owner_insert on public.fin_transfers for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and (from_account_id is null or exists (select 1 from public.fin_accounts a where a.id = from_account_id and a.created_by = (select auth.uid())))
    and (to_account_id is null or exists (select 1 from public.fin_accounts a where a.id = to_account_id and a.created_by = (select auth.uid())))
    and (support_item_id is null or private.fin_owns_item(support_item_id))
    and (reverses_id is null or exists (select 1 from public.fin_transfers t where t.id = reverses_id and t.created_by = (select auth.uid()))));
grant select, insert, update, delete on public.fin_accounts to authenticated;
grant select, insert on public.fin_transfers to authenticated;
revoke all on public.fin_accounts, public.fin_transfers from anon;
drop trigger if exists fin_accounts_keep_owner on public.fin_accounts;
create trigger fin_accounts_keep_owner before update on public.fin_accounts
  for each row execute function private.fin_keep_owner();

-- ---------------------------------------------------------------- 3. sharing
-- What the partner sees even after a separation: the name and currency of
-- the item at the time it was shared (the item itself becomes unreadable).
alter table public.fin_item_permissions add column if not exists title_snapshot text
  check (title_snapshot is null or char_length(title_snapshot) <= 120);
alter table public.fin_item_permissions add column if not exists currency_snapshot text
  check (currency_snapshot is null or currency_snapshot ~ '^[A-Z]{3}$');
alter table public.fin_item_permissions drop constraint if exists fin_permissions_share_shape;
alter table public.fin_item_permissions add constraint fin_permissions_share_shape check (
  (share_role = 'view' and share_amount is null and share_percent is null) or
  (share_role in ('split', 'joint') and ((share_amount is null) <> (share_percent is null))));

-- The partner's own share payments (A3): owned by the partner, in their
-- storage, insert-only (A9). The item owner may read them while sharing is on.
create table if not exists public.fin_share_payments (
  id uuid primary key default gen_random_uuid(),
  permission_id uuid not null references public.fin_item_permissions(id) on delete cascade,
  private_space_id uuid not null references public.user_private_spaces(owner_id) on delete cascade,
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  occurrence_no integer not null check (occurrence_no between 1 and 2400),
  due_on date not null,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  expected_amount numeric(15,4) not null check (expected_amount >= 0),
  status text not null check (status in ('done', 'not_done', 'partial')),
  actual_amount numeric(15,4) check (actual_amount is null or actual_amount >= 0),
  paid_on date,
  created_at timestamptz not null default now(),
  constraint fin_share_payments_owner check (private_space_id = created_by),
  constraint fin_share_payments_partial_amount check (status <> 'partial' or actual_amount is not null),
  constraint fin_share_payments_not_done_amount check (status <> 'not_done' or actual_amount is null)
);
create index if not exists fin_share_payments_perm_idx on public.fin_share_payments(permission_id, occurrence_no);
create index if not exists fin_share_payments_owner_idx on public.fin_share_payments(private_space_id);

create or replace function private.fin_share_is_active(p_permission uuid)
returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from public.fin_item_permissions p
    where p.id = p_permission and p.accepted_at is not null and p.revoked_at is null
      and ((p.grantee_id = (select auth.uid()) and private.qa_is_current_partner(p.owner_id))
        or (p.owner_id = (select auth.uid()) and private.qa_is_current_partner(p.grantee_id))));
$f$;
revoke all on function private.fin_share_is_active(uuid) from public, anon;
grant execute on function private.fin_share_is_active(uuid) to authenticated;

alter table public.fin_share_payments enable row level security;
drop policy if exists fin_share_payments_own_read on public.fin_share_payments;
create policy fin_share_payments_own_read on public.fin_share_payments for select to authenticated
  using (private_space_id = (select auth.uid()) and created_by = (select auth.uid()));
drop policy if exists fin_share_payments_owner_read on public.fin_share_payments;
create policy fin_share_payments_owner_read on public.fin_share_payments for select to authenticated
  using (exists (select 1 from public.fin_item_permissions p where p.id = permission_id
    and p.owner_id = (select auth.uid())) and private.fin_share_is_active(permission_id));
drop policy if exists fin_share_payments_insert on public.fin_share_payments;
create policy fin_share_payments_insert on public.fin_share_payments for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and exists (select 1 from public.fin_item_permissions p where p.id = permission_id
      and p.grantee_id = (select auth.uid()) and p.share_role in ('split', 'joint'))
    and private.fin_share_is_active(permission_id));
grant select, insert on public.fin_share_payments to authenticated;
revoke all on public.fin_share_payments from anon;

-- No second settling share payment for the same payment (as 0329 for owners).
create or replace function private.fin_share_payment_check()
returns trigger language plpgsql security definer set search_path to '' as $f$
declare paid numeric; settled boolean;
begin
  perform pg_advisory_xact_lock(hashtextextended(new.permission_id::text || '#' || new.occurrence_no, 1));
  select bool_or(status = 'done'),
         coalesce(sum(case when status = 'done' then coalesce(actual_amount, expected_amount)
                           when status = 'partial' then actual_amount else 0 end), 0)
    into settled, paid
    from public.fin_share_payments where permission_id = new.permission_id and occurrence_no = new.occurrence_no;
  if coalesce(settled, false) or (new.expected_amount > 0 and paid >= new.expected_amount) then
    raise exception 'This payment is already settled. Add a correction instead.' using errcode = '23514';
  end if;
  return new;
end $f$;
revoke all on function private.fin_share_payment_check() from public, anon, authenticated;
drop trigger if exists fin_share_payment_check on public.fin_share_payments;
create trigger fin_share_payment_check before insert on public.fin_share_payments
  for each row execute function private.fin_share_payment_check();

-- Notifications may point at a finance share.
alter table public.space_notifications drop constraint if exists space_notifications_object_kind_check;
alter table public.space_notifications add constraint space_notifications_object_kind_check
  check (object_kind = any (array['activity','letter','calendar','gesture','note','checkin','checkin_request',
    'experience','trip','occasion','task','reminder','scrapbook','memory','space','place','counter','finance']));

-- The owner shares one item with their current partner (A4). Any open share
-- of the same item with that partner is replaced. The partner is told; the
-- message names the item, never an amount.
create or replace function public.fin_share_item(p_item uuid, p_role text,
  p_share_amount numeric default null, p_share_percent numeric default null)
returns uuid language plpgsql security definer set search_path to '' as $f$
declare me uuid := auth.uid(); it record; partner uuid; couple uuid; perm uuid;
begin
  if me is null then raise exception 'Sign in first' using errcode = '42501'; end if;
  if private.qa_is_account_in_finalization(me) then
    raise exception 'Account finalization has started; content changes are disabled' using errcode = '42501';
  end if;
  select * into it from public.fin_items where id = p_item and created_by = me and private_space_id = me and archived_at is null;
  if not found then raise exception 'This item is not yours' using errcode = '42501'; end if;
  if it.kind = 'income' and p_role <> 'view' then raise exception 'Income can only be shown, not split'; end if;
  couple := private.couple_space_id(me);
  select m.user_id into partner from public.space_members m where m.space_id = couple and m.user_id <> me limit 1;
  if couple is null or partner is null or not private.qa_is_current_partner(partner) then
    raise exception 'Connect with your partner first';
  end if;
  update public.fin_item_permissions set revoked_at = now()
   where item_id = p_item and grantee_id = partner and revoked_at is null;
  insert into public.fin_item_permissions(item_id, owner_id, grantee_id, share_role, share_amount, share_percent,
      title_snapshot, currency_snapshot)
    values (p_item, me, partner, p_role,
      case when p_role = 'view' then null else p_share_amount end,
      case when p_role = 'view' then null else p_share_percent end,
      left(it.title, 120), it.currency)
    returning id into perm;
  insert into public.space_notifications(space_id, recipient_id, actor_id, kind, object_kind, object_id, headline, detail,
      generated_automatically)
    values (couple, partner, me, 'message', 'finance', perm, left(it.title, 180),
      case p_role when 'view' then 'Shared a finance item with you'
        else 'Asks you to share a payment. Open Finances to accept or decline.' end, true)
    on conflict (recipient_id, kind, object_id) do update set headline = excluded.headline,
      detail = excluded.detail, created_at = now(), read_at = null;
  return perm;
end $f$;
revoke all on function public.fin_share_item(uuid, text, numeric, numeric) from public, anon;
grant execute on function public.fin_share_item(uuid, text, numeric, numeric) to authenticated;

-- Everything the partner may see about items shared with them, in one call:
-- the owner's partner check happens here, so a former partner gets nothing.
create or replace function public.fin_shared_with_me()
returns jsonb language sql stable security definer set search_path to '' as $f$
  select coalesce(jsonb_agg(jsonb_build_object(
      'permission', jsonb_build_object('id', p.id, 'share_role', p.share_role, 'share_amount', p.share_amount::text,
        'share_percent', p.share_percent::text, 'accepted_at', p.accepted_at, 'revoked_at', p.revoked_at,
        'title_snapshot', p.title_snapshot, 'currency_snapshot', p.currency_snapshot, 'owner_id', p.owner_id,
        'created_at', p.created_at),
      'item', case when p.accepted_at is not null and p.revoked_at is null and private.qa_is_current_partner(p.owner_id)
        then (select to_jsonb(i) - 'notes' - 'private_space_id' - 'payment_link'
              || jsonb_build_object('amount', i.amount::text, 'change_amount', i.change_amount::text,
                   'change_percent', i.change_percent::text, 'balloon_amount', i.balloon_amount::text)
              from public.fin_items i where i.id = p.item_id) end,
      'payments', case when p.accepted_at is not null and p.revoked_at is null and private.qa_is_current_partner(p.owner_id)
        then (select coalesce(jsonb_agg(jsonb_build_object('occurrence_no', y.occurrence_no, 'due_on', y.due_on,
                'expected_amount', y.expected_amount::text, 'status', y.status, 'actual_amount', y.actual_amount::text)), '[]'::jsonb)
              from public.fin_payments y where y.item_id = p.item_id) end
    ) order by p.created_at desc), '[]'::jsonb)
  from public.fin_item_permissions p
  where p.grantee_id = (select auth.uid())
    and (p.revoked_at is null or p.accepted_at is not null);
$f$;
revoke all on function public.fin_shared_with_me() from public, anon;
grant execute on function public.fin_shared_with_me() to authenticated;

do $fence$
declare t text;
begin
  foreach t in array array['fin_accounts','fin_transfers','fin_share_payments'] loop
    execute format('drop trigger if exists qa_finalization_write_fence on public.%I', t);
    execute format('create trigger qa_finalization_write_fence before insert or update or delete on public.%I
      for each row execute function private.qa_reject_finalizing_user_writes()', t);
  end loop;
end $fence$;
