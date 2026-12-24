-- D217 (0355). Runs inside a transaction and rolls back; needs one user with a session.
begin;
do $$
declare who uuid; sess uuid; mine uuid:=gen_random_uuid(); lost uuid:=gen_random_uuid(); n int;
begin
 select user_id,id into who,sess from auth.sessions order by created_at desc limit 1;
 if who is null then raise exception 'needs a signed-in test user'; end if;
 perform set_config('request.jwt.claims',json_build_object('sub',who,'role','authenticated','session_id',sess)::text,true);
 perform public.register_push_device(mine,repeat('m',40),'android',true);
 perform public.register_push_device(lost,repeat('l',40),'android',true);
 perform public.stop_other_push_devices(mine);
 select count(*) into n from public.push_devices where user_id=who and enabled;
 if n<>1 or not (select enabled from public.push_devices where user_id=who and device_id=mine) then
  raise exception 'only the kept device may stay on, got %',n; end if;
 if exists(select 1 from private.push_action_tokens where recipient_id=who and used_at is null) then
  raise exception 'open action tokens survived'; end if;
 -- A token whose session was ended cannot switch the lost phone on again.
 perform set_config('request.jwt.claims',json_build_object('sub',who,'role','authenticated','session_id',gen_random_uuid())::text,true);
 begin
  perform public.register_push_device(lost,repeat('l',40),'android',true);
  raise exception 'ended session was accepted';
 exception when sqlstate '28000' then null; end;
 if (select enabled from public.push_devices where user_id=who and device_id=lost) then
  raise exception 'lost phone is on'; end if;
 if has_function_privilege('anon','public.stop_other_push_devices(uuid)','execute') then
  raise exception 'anon can call it'; end if;
end $$;
rollback;
