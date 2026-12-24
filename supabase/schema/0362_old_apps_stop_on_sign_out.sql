-- D225. Requires 0354 and 0355. QA first, Production only with the owner's approval.
-- Notifications after sign-out (D216) start with the app version that announces them. Earlier
-- versions register as not rich, and keep stopping on sign-out as they did before.
create or replace function public.disable_push_device(p_device_id uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then return; end if;
 update public.push_devices set signed_out_at=now(),last_seen_at=now(),
  enabled=enabled and rich and not private.account_deletion_pending(auth.uid())
 where user_id=auth.uid() and device_id=p_device_id;
end $$;
