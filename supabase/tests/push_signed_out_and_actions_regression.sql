-- QA only, after 0355. Rollback-only: no content, device or notification is kept.
begin;
do $$
declare
 me uuid; peer uuid; dev uuid:=gen_random_uuid(); rid uuid; nid uuid; tok text; r record; n int;
 fcm text:='regression-'||gen_random_uuid(); before_actions int;
 me_session uuid:=gen_random_uuid(); peer_session uuid:=gen_random_uuid();
begin
 select p.id into strict me from public.profiles p join public.user_private_spaces s on s.owner_id=p.id
  where not exists(select 1 from public.account_deletion_requests x where x.user_id=p.id)
  order by p.id limit 1;
 select p.id into strict peer from public.profiles p where p.id<>me
  and not exists(select 1 from public.account_deletion_requests x where x.user_id=p.id) order by p.id limit 1;
 -- Isolate the queue and this user's phones inside the transaction.
 update private.push_outbox set state='dead' where state in ('pending','leased');
 update public.push_devices set enabled=false where user_id in (me,peer);
 insert into auth.sessions(id,user_id,created_at,updated_at)
  values(me_session,me,now(),now()),(peer_session,peer,now(),now());
 perform set_config('request.jwt.claim.sub',me::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',me,'role','authenticated','session_id',me_session)::text,true);
 -- The installed apps' three-argument call still works and gets no buttons.
 perform public.register_push_device(p_device_id=>dev,p_fcm_token=>fcm,p_platform=>'android');
 assert (select not rich and enabled and signed_out_at is null from public.push_devices where user_id=me and device_id=dev),'old call';
 -- An app version without the D216 notice still stops on sign-out (D225).
 perform public.disable_push_device(dev);
 assert (select not enabled from public.push_devices where user_id=me and device_id=dev),'old app stops';
 perform public.register_push_device(dev,fcm,'android',true);
 insert into public.reminders(created_by,private_space_id,title,visibility,due_at)
  values(me,me,'Push regression','private',now()) returning id into rid;
 insert into public.reminder_recipients(reminder_id,recipient_id,state,next_alert_at)
  values(rid,me,'pending',now()) on conflict do nothing;
 -- Sign out, then a reminder is due: it is still delivered, with a token.
 perform public.disable_push_device(dev);
 assert (select enabled and signed_out_at is not null from public.push_devices where user_id=me and device_id=dev),'signed out stays on';
 insert into public.space_notifications(recipient_id,actor_id,private_space_id,kind,object_kind,object_id,headline)
  values(me,me,me,'reminder','reminder',rid,'Push regression') returning id into nid;
 perform set_config('request.jwt.claim.role','service_role',true);
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 select * into strict r from public.claim_push_outbox(25);
 assert r.notification_id=nid and r.rich and r.action_set='reminder' and length(r.action_token)=64,'rich claim';
 tok:=r.action_token;
 assert not exists(select 1 from private.push_action_tokens where encode(token_hash,'hex')=tok),'only the hash is stored';
 -- No session at all from here on.
 perform set_config('request.jwt.claim.sub','',true);
 perform set_config('request.jwt.claim.role','anon',true);
 perform set_config('request.jwt.claims','{"role":"anon"}',true);
 assert public.push_reminder_action(repeat('0',64),'done')='expired','unknown token';
 assert public.push_reminder_action(tok,'reopen')='invalid','other actions refused';
 select count(*) into before_actions from public.reminder_actions where reminder_id=rid;
 assert public.push_reminder_action(tok,'snooze')='ok','snooze';
 assert auth.uid() is null,'identity does not leak out of the call';
 assert (select snoozed_until between now()+interval '59 minutes' and now()+interval '61 minutes'
   from public.reminder_recipients where reminder_id=rid and recipient_id=me),'snoozed one hour';
 assert (select read_at is not null from public.space_notifications where id=nid),'marked read';
 assert public.push_reminder_action(tok,'done')='already','single use';
 assert (select count(*) from public.reminder_actions where reminder_id=rid)=before_actions+1,'one action';
 -- The snoozed reminder stays quiet for the hour, then alerts again with fresh buttons.
 perform private.dispatch_due_reminders(now()+interval '59 minutes');
 assert (select read_at is not null from public.space_notifications where id=nid),'quiet while snoozed';
 perform private.dispatch_due_reminders(now()+interval '61 minutes');
 assert (select read_at is null from public.space_notifications where id=nid),'alerts again after the hour';
 update private.push_outbox set next_attempt_at=now() where notification_id=nid and state='pending';
 perform set_config('request.jwt.claim.role','service_role',true);
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 select * into strict r from public.claim_push_outbox(25) c where c.notification_id=nid;
 assert r.action_set='reminder' and length(r.action_token)=64 and r.action_token<>tok,'second push has new buttons';
 -- Answered in the app after the notification: the button does nothing.
 perform set_config('request.jwt.claim.role','service_role',true);
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 tok:=private.issue_push_action_token(nid,me,rid);
 assert public.push_reminder_action(tok,'done')='already','answered in the app';
 -- Expired token.
 tok:=private.issue_push_action_token(nid,me,rid);
 update private.push_action_tokens set expires_at=now()-interval '1 second'
  where token_hash=extensions.digest(tok,'sha256');
 assert public.push_reminder_action(tok,'done')='expired','expired';
 -- Pending deletion silences the signed-out phone.
 insert into public.account_deletion_requests(user_id,requested_at,purge_after)
  values(me,now(),now()+interval '7 days');
 -- A repeated alert reuses its row (one per recipient, kind and object).
 update public.space_notifications set created_at=now()-interval '30 seconds',read_at=null where id=nid;
 assert exists(select 1 from private.push_outbox where notification_id=nid and state='pending'),'alert queued again';
 select count(*) into n from public.claim_push_outbox(25);
 assert n=0,'pending deletion is silent';
 delete from public.account_deletion_requests where user_id=me;
 -- Another account on the same phone, even with a new token, takes it over.
 perform set_config('request.jwt.claim.sub',peer::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',peer,'role','authenticated','session_id',peer_session)::text,true);
 perform public.register_push_device(dev,fcm||'-new','android',true);
 assert (select not enabled from public.push_devices where user_id=me and device_id=dev),'previous owner stops';
 assert not has_function_privilege('anon','public.claim_push_outbox(integer)','execute'),'claim is private';
 assert not has_function_privilege('anon','private.issue_push_action_token(uuid,uuid,uuid)','execute'),'issue is private';
end $$;
rollback;
