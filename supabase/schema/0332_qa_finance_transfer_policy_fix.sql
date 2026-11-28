-- 0332 (28 Nov 2026): fix found by the QA access check of 0330. The insert
-- policy of fin_transfers looked up fin_transfers itself (for reverses_id),
-- which Postgres refuses as "infinite recursion detected in policy". The
-- check now goes through a helper function. QA first; Production at go-live.
create or replace function private.fin_owns_transfer(p_transfer uuid)
returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (select 1 from public.fin_transfers t
    where t.id = p_transfer and t.created_by = (select auth.uid()) and t.private_space_id = (select auth.uid()));
$f$;
revoke all on function private.fin_owns_transfer(uuid) from public, anon;
grant execute on function private.fin_owns_transfer(uuid) to authenticated;

drop policy if exists fin_transfers_owner_insert on public.fin_transfers;
create policy fin_transfers_owner_insert on public.fin_transfers for insert to authenticated
  with check (private_space_id = (select auth.uid()) and created_by = (select auth.uid())
    and (from_account_id is null or exists (select 1 from public.fin_accounts a where a.id = from_account_id and a.created_by = (select auth.uid())))
    and (to_account_id is null or exists (select 1 from public.fin_accounts a where a.id = to_account_id and a.created_by = (select auth.uid())))
    and (support_item_id is null or private.fin_owns_item(support_item_id))
    and (reverses_id is null or private.fin_owns_transfer(reverses_id)));
