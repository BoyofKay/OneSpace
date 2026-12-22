-- D192. Only verified store responses can grant a paid period. No production
-- launch, secrets or test products are installed by this migration.
create function private.subscription_account_token()
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); token uuid;
begin
 if actor is null or not exists(select 1 from private.subscription_rollout
      where not qa and rollout_at<=now()) then
   raise exception 'Store disabled' using errcode='42501';
 end if;
 insert into private.subscription_accounts(user_id) values(actor) on conflict do nothing;
 select store_account into strict token from private.subscription_accounts where user_id=actor;
 return token;
end $$;
revoke all on function private.subscription_account_token() from public,anon;
grant execute on function private.subscription_account_token() to authenticated;
create function public.subscription_purchase_account()
returns uuid language sql security invoker set search_path='' as $$
 select private.subscription_account_token()
$$;
revoke all on function public.subscription_purchase_account() from public,anon;
grant execute on function public.subscription_purchase_account() to authenticated;

-- Only the privileged verifier can read or refresh receipts. The verification
-- time is taken before the store lookup so stale replies cannot undo refunds.
create function private.write_subscription_receipt(
 p_user uuid,p_account uuid,p_store text,p_reference text,p_plan text,
 p_start timestamptz,p_end timestamptz,p_renew boolean,p_checked timestamptz
) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_user is null or p_account is null or p_checked is null or
    p_checked>now()+interval '1 minute' or p_checked<now()-interval '5 minutes' or
    not exists(select 1 from private.subscription_rollout where not qa and rollout_at<=now()) or
    not exists(select 1 from private.subscription_accounts where user_id=p_user and store_account=p_account)
    then raise exception 'Not allowed' using errcode='42501'; end if;
 insert into private.subscription_receipts(store,store_reference,user_id,plan,starts_at,ends_at,auto_renew,checked_at)
 values(p_store,p_reference,p_user,p_plan,p_start,p_end,p_renew,p_checked)
 on conflict(store,store_reference) do update set
   plan=excluded.plan, starts_at=excluded.starts_at, ends_at=excluded.ends_at,
   auto_renew=excluded.auto_renew, checked_at=excluded.checked_at
 where subscription_receipts.user_id=excluded.user_id and subscription_receipts.checked_at<=excluded.checked_at;
 return found;
end $$;
revoke all on function private.write_subscription_receipt from public,anon,authenticated;
grant execute on function private.write_subscription_receipt to service_role;
create function public.record_subscription_receipt(
 p_user uuid,p_account uuid,p_store text,p_reference text,p_plan text,
 p_start timestamptz,p_end timestamptz,p_renew boolean,p_checked timestamptz
) returns boolean language sql security invoker set search_path='' as $$
 select private.write_subscription_receipt(p_user,p_account,p_store,p_reference,p_plan,p_start,p_end,p_renew,p_checked)
$$;
revoke all on function public.record_subscription_receipt from public,anon,authenticated;
grant execute on function public.record_subscription_receipt to service_role;
create index subscription_recheck_due on private.subscription_receipts(checked_at);
create function private.due_subscription_receipts()
returns table(user_id uuid,store text,store_reference text)
language sql stable security definer set search_path='' as $$
 select r.user_id,r.store,r.store_reference from private.subscription_receipts r
 cross join private.subscription_rollout cfg
 where not cfg.qa and cfg.rollout_at<=now() and r.ends_at>now()-interval '60 days'
 and r.checked_at < now() - case
   when abs(extract(epoch from r.ends_at-now()))<86400 then interval '10 minutes'
   when r.ends_at<=now() then interval '12 hours'
   else interval '3 hours' end
 order by r.checked_at limit 40
$$;
revoke all on function private.due_subscription_receipts() from public,anon,authenticated;
grant execute on function private.due_subscription_receipts() to service_role;
create function public.due_subscription_receipts()
returns table(user_id uuid,store text,store_reference text)
language sql stable security invoker set search_path='' as $$
 select * from private.due_subscription_receipts()
$$;
revoke all on function public.due_subscription_receipts() from public,anon,authenticated;
grant execute on function public.due_subscription_receipts() to service_role;
notify pgrst,'reload schema';
