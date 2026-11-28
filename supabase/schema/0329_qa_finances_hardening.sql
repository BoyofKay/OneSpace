-- 0329 (28 Nov 2026, D136): Finances hardening after the review of iterations 1 and 2.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- 1. 'skipped' confirmations: a paused item records the payments that fell
--    inside the pause when it is resumed, so they never return as overdue.
-- 2. A payment that is already settled (done, skipped, or fully paid) cannot
--    get another payment record (a double tap or a second phone would
--    otherwise count the money twice in spending and budgets).
-- 3. Once payments are confirmed, an item's schedule and currency are locked
--    (changing them would renumber or re-price confirmed records, A9), and its
--    end cannot move before a confirmed payment.

-- ---------------------------------------------------------------- 1. skipped
alter table public.fin_payments drop constraint if exists fin_payments_status_check;
alter table public.fin_payments add constraint fin_payments_status_check
  check (status in ('done', 'not_done', 'partial', 'skipped'));
alter table public.fin_payments drop constraint if exists fin_payments_skipped_amount;
alter table public.fin_payments add constraint fin_payments_skipped_amount
  check (status <> 'skipped' or actual_amount is null);
alter table public.fin_payment_corrections drop constraint if exists fin_payment_corrections_status_check;
alter table public.fin_payment_corrections add constraint fin_payment_corrections_status_check
  check (status in ('done', 'not_done', 'partial', 'skipped'));

-- ---------------------------------------------------------------- 2. no double settling
-- Status of one record after its latest correction.
create or replace function private.fin_effective_status(p_payment uuid)
returns text language sql stable security definer set search_path to '' as $f$
  select coalesce(
    (select c.status from public.fin_payment_corrections c where c.payment_id = p_payment
      order by c.created_at desc, c.id desc limit 1),
    (select p.status from public.fin_payments p where p.id = p_payment));
$f$;
revoke all on function private.fin_effective_status(uuid) from public, anon, authenticated;

create or replace function private.fin_effective_paid(p_payment uuid)
returns numeric language sql stable security definer set search_path to '' as $f$
  select case
    when x.st in ('not_done', 'skipped') then 0
    when x.st = 'done' then coalesce(x.act, x.exp)
    else coalesce(x.act, 0) end
  from (
    select coalesce(c.status, p.status) st,
           case when c.id is null then p.actual_amount else c.actual_amount end act,
           p.expected_amount exp
      from public.fin_payments p
      left join lateral (select y.id, y.status, y.actual_amount from public.fin_payment_corrections y
        where y.payment_id = p.id order by y.created_at desc, y.id desc limit 1) c on true
     where p.id = p_payment) x;
$f$;
revoke all on function private.fin_effective_paid(uuid) from public, anon, authenticated;

create or replace function private.fin_payment_check()
returns trigger language plpgsql security definer set search_path to '' as $f$
declare it record; settled boolean; paid numeric; expected numeric;
begin
  select currency, payment_count into it from public.fin_items where id = new.item_id;
  if it.currency is distinct from new.currency then
    raise exception 'Payment currency must match the item' using errcode = '23514';
  end if;
  if it.payment_count is not null and new.occurrence_no > it.payment_count then
    raise exception 'This plan has no payment number %', new.occurrence_no using errcode = '23514';
  end if;
  -- One payment at a time per expected payment (also serializes two phones).
  perform pg_advisory_xact_lock(hashtextextended(new.item_id::text || '#' || new.occurrence_no, 0));
  select bool_or(private.fin_effective_status(p.id) in ('done', 'skipped')),
         coalesce(sum(private.fin_effective_paid(p.id)), 0),
         max(p.expected_amount)
    into settled, paid, expected
    from public.fin_payments p
   where p.item_id = new.item_id and p.occurrence_no = new.occurrence_no;
  if coalesce(settled, false) or (expected is not null and expected > 0 and paid >= expected) then
    raise exception 'This payment is already settled. Add a correction instead.' using errcode = '23514';
  end if;
  return new;
end $f$;
revoke all on function private.fin_payment_check() from public, anon, authenticated;

-- ---------------------------------------------------------------- 3. schedule lock
create or replace function private.fin_item_schedule_lock()
returns trigger language plpgsql security definer set search_path to '' as $f$
declare last_no integer; last_due date;
begin
  select max(occurrence_no), max(due_on) into last_no, last_due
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
  return new;
end $f$;
revoke all on function private.fin_item_schedule_lock() from public, anon, authenticated;
drop trigger if exists fin_item_schedule_lock on public.fin_items;
create trigger fin_item_schedule_lock before update on public.fin_items
  for each row execute function private.fin_item_schedule_lock();
