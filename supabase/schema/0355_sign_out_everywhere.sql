-- D217. Requires 0354. QA first, Production only with the owner's approval.
-- "Sign out of all devices" is for a lost phone, so its notifications must stop too.
-- (An ordinary sign-out keeps them: D216.)
set local lock_timeout = '5s';

-- The access token stays valid for up to an hour after its session was ended.
-- Without the session check the lost phone could switch its notifications back on.
create or replace function public.register_push_device(
 p_device_id uuid,p_fcm_token text,p_platform text,p_rich boolean default false)
returns void language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 if who is null or p_device_id is null or
   length(coalesce(p_fcm_token,'')) not between 24 and 4096 or
   p_platform not in ('android','ios') then
  raise exception 'Invalid push-device registration';
 end if;
 if not exists(select 1 from auth.sessions s
  where s.id=nullif(auth.jwt()->>'session_id','')::uuid and s.user_id=who) then
  raise exception 'This sign-in has ended' using errcode='28000';
 end if;
 -- The phone now belongs to this account: the previous owner's notifications stop here.
 update public.push_devices set enabled=false
 where user_id<>who and enabled and (fcm_token=p_fcm_token or device_id=p_device_id);
 insert into public.push_devices(user_id,device_id,fcm_token,platform,enabled,rich)
 values(who,p_device_id,p_fcm_token,p_platform,true,coalesce(p_rich,false))
 on conflict(user_id,device_id) do update
 set fcm_token=excluded.fcm_token,platform=excluded.platform,rich=excluded.rich,
     enabled=true,signed_out_at=null,last_seen_at=now();
end $$;

create function public.stop_other_push_devices(p_keep_device_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 if who is null then raise exception 'Not signed in' using errcode='28000'; end if;
 update public.push_devices set enabled=false,signed_out_at=coalesce(signed_out_at,now())
 where user_id=who and enabled and device_id is distinct from p_keep_device_id;
 -- Buttons on notifications already shown there work without a session.
 delete from private.push_action_tokens where recipient_id=who and used_at is null;
end $$;
revoke all on function public.stop_other_push_devices(uuid) from public,anon,authenticated;
grant execute on function public.stop_other_push_devices(uuid) to authenticated;
