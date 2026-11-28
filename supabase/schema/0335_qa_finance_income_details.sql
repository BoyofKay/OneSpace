-- 0335 (28 Nov 2026, D140): owner feedback "the income form is the same as the
-- bills". Income gets its own details: the kind of income, who pays it and the
-- account it is paid into (optional). Only income items may carry them.
-- QA first; Production at go-live.
alter table public.fin_items add column if not exists income_type text
  check (income_type is null or income_type in ('salary', 'freelance', 'business', 'rental', 'pension',
    'benefits', 'support', 'investment', 'other'));
alter table public.fin_items add column if not exists payer text
  check (payer is null or char_length(btrim(payer)) between 1 and 80);
alter table public.fin_items add column if not exists into_account_id uuid
  references public.fin_accounts(id) on delete set null;
alter table public.fin_items drop constraint if exists fin_items_income_details_shape;
alter table public.fin_items add constraint fin_items_income_details_shape check (
  kind = 'income' or (income_type is null and payer is null and into_account_id is null));
create index if not exists fin_items_into_account_idx on public.fin_items(into_account_id) where into_account_id is not null;

-- The account must be the owner's own.
create or replace function private.fin_item_account_check()
returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  if new.into_account_id is not null and not exists (select 1 from public.fin_accounts a
      where a.id = new.into_account_id and a.created_by = new.created_by) then
    raise exception 'Unknown account' using errcode = '42501';
  end if;
  return new;
end $f$;
revoke all on function private.fin_item_account_check() from public, anon, authenticated;
drop trigger if exists fin_item_account_check on public.fin_items;
create trigger fin_item_account_check before insert or update of into_account_id on public.fin_items
  for each row execute function private.fin_item_account_check();
