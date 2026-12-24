-- D216. Requires 0352. QA first, Production only with the owner's approval.
-- 1. A signed-out phone keeps receiving its owner's notifications (owner decision).
--    It stops when another account registers the same phone, or while deletion is pending.
-- 2. App versions that can draw buttons receive an action set and, for reminders, a
--    single-use token so Done / Snooze also work without a session.
set local lock_timeout = '5s';

alter table public.push_devices
 add column signed_out_at timestamptz,
 add column rich boolean not null default false;

create table private.push_action_tokens(
 token_hash bytea primary key,
 notification_id uuid not null references public.space_notifications(id) on delete cascade,
 recipient_id uuid not null references auth.users(id) on delete cascade,
 reminder_id uuid not null,
 issued_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '48 hours',
 used_at timestamptz
);
create index push_action_tokens_notification on private.push_action_tokens(notification_id);
create index push_action_tokens_recipient on private.push_action_tokens(recipient_id);
create index push_action_tokens_expiry on private.push_action_tokens(expires_at);
alter table private.push_action_tokens enable row level security;
revoke all on private.push_action_tokens from public,anon,authenticated;

-- One signature with a default keeps the installed apps' three-argument call working.
drop function public.register_push_device(uuid,text,text);
create function public.register_push_device(
 p_device_id uuid,p_fcm_token text,p_platform text,p_rich boolean default false)
returns void language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 if who is null or p_device_id is null or
   length(coalesce(p_fcm_token,'')) not between 24 and 4096 or
   p_platform not in ('android','ios') then
  raise exception 'Invalid push-device registration';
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
revoke all on function public.register_push_device(uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function public.register_push_device(uuid,text,text,boolean) to authenticated,service_role;

create function private.account_deletion_pending(p_user uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.account_deletion_requests x
  where x.user_id=p_user and x.cancelled_at is null)
$$;
revoke all on function private.account_deletion_pending(uuid) from public,anon,authenticated;

-- Installed apps call this on sign-out. The name stays for compatibility.
create or replace function public.disable_push_device(p_device_id uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then return; end if;
 update public.push_devices set signed_out_at=now(),last_seen_at=now(),
  enabled=enabled and not private.account_deletion_pending(auth.uid())
 where user_id=auth.uid() and device_id=p_device_id;
end $$;

create function private.push_action_set(p_kind text,p_object_kind text) returns text
language sql immutable set search_path='' as $$
 select case
  when p_kind='reminder' and p_object_kind='reminder' then 'reminder'
  when p_kind in ('message','trip_message','experience_comment','mention','reply',
    'checkin_request') then 'reply'
  when p_kind in ('letter','checkin_response','checkin_shared') then 'read'
  when p_kind in ('event','trip_suggestion','trip_document','experience_suggestion',
    'occasion_shared') or (p_kind='reminder' and p_object_kind='calendar') then 'view'
 end
$$;
revoke all on function private.push_action_set(text,text) from public,anon,authenticated;

create function private.issue_push_action_token(p_notification uuid,p_recipient uuid,p_reminder uuid)
returns text language plpgsql security definer set search_path='' as $$
declare v_token text:=encode(extensions.gen_random_bytes(32),'hex');
begin
 insert into private.push_action_tokens(token_hash,notification_id,recipient_id,reminder_id)
 values(extensions.digest(v_token,'sha256'),p_notification,p_recipient,p_reminder);
 return v_token;
end $$;
revoke all on function private.issue_push_action_token(uuid,uuid,uuid) from public,anon,authenticated;

drop function public.claim_push_outbox(integer);
create function public.claim_push_outbox(p_limit integer default 25)
returns table(delivery_id uuid,registration_token text,notification_id uuid,title text,
 body text,tag text,summary boolean,platform text,rich boolean,locale text,
 action_set text,action_token text)
language plpgsql security definer set search_path='' as $$
begin
 if auth.role() is distinct from 'service_role'
 then raise exception 'Backend service authorization required';end if;

 delete from private.push_action_tokens t where t.expires_at<now()-interval '1 day';

 update private.push_outbox o set state='dead',lease_until=null,
   last_error='Read in the app before delivery'
 from public.space_notifications n
 where n.id=o.notification_id and o.state='pending' and n.read_at is not null;

 with held as(
   select o.id,o.device_record_id,
     row_number() over(partition by o.device_record_id order by n.created_at desc,o.id) rn,
     count(*) over(partition by o.device_record_id) cnt
   from private.push_outbox o
   join public.space_notifications n on n.id=o.notification_id
   where o.state='pending' and o.quiet_deferred and o.next_attempt_at<=now())
 update private.push_outbox o set
   state=case when h.rn>1 then 'sent' else o.state end,
   sent_at=case when h.rn>1 then now() else o.sent_at end,
   last_error=case when h.rn>1 then 'Folded into the wake-up summary' else o.last_error end,
   fold_count=case when h.rn=1 then h.cnt-1 else o.fold_count end
 from held h where h.id=o.id and h.cnt>1;

 return query
 with candidates as(
   select o.id from private.push_outbox o
   join public.push_devices d on d.id=o.device_record_id
   join public.space_notifications n on n.id=o.notification_id
   where o.state in ('pending','leased')
     and (o.state='pending' or o.lease_until<now())
     and o.next_attempt_at<=now() and o.attempts<8
     and d.enabled and n.recipient_id=d.user_id
     and (d.signed_out_at is null or not private.account_deletion_pending(d.user_id))
     and (
       (n.private_space_id=n.recipient_id and n.space_id is null
        and n.actor_id=n.recipient_id and (
         (n.kind='reminder' and n.object_kind='reminder')
         or (n.kind='announcement' and n.object_kind='announcement' and n.read_at is null
          and exists (select 1 from private.announcement_consent a where a.user_id=n.recipient_id)
          and not private.account_deletion_pending(n.recipient_id))
        ))
       or (n.private_space_id is null and exists(select 1 from public.space_members m
        where m.space_id=n.space_id and m.user_id=n.recipient_id))
     )
   order by o.next_attempt_at,o.created_at
   limit least(greatest(coalesce(p_limit,25),1),50)
   for update of o skip locked
 ),
 claimed as(
   update private.push_outbox o set state='leased',
      lease_until=now()+interval '3 minutes',attempts=o.attempts+1
   from candidates c where o.id=c.id
   returning o.id,o.device_record_id,o.notification_id,o.fold_count
 ),
 ready as(
   select c.id,c.fold_count,d.fcm_token,d.platform,d.rich,n.id as nid,n.kind,n.object_kind,
     n.object_id,n.recipient_id,n.push_title,n.push_body,
     case when p.locale='ar' then 'ar' else 'en' end as loc,
     case when d.rich and c.fold_count=0
       then private.push_action_set(n.kind,n.object_kind) end as actions
   from claimed c
   join public.push_devices d on d.id=c.device_record_id
   join public.space_notifications n on n.id=c.notification_id
   left join public.profiles p on p.id=n.recipient_id
 )
 select r.id,r.fcm_token,r.nid,
   case when r.fold_count>0 then
     case when r.loc='ar' then 'أثناء نومك' else 'While you were asleep' end
     else coalesce(r.push_title,'OneSpace') end,
   case when r.fold_count>0 then
     (r.fold_count+1)::text||case when r.loc='ar'
       then ' تحديثات · آخرها: ' else ' updates · latest: ' end||coalesce(r.push_title,'')
     else coalesce(r.push_body,'') end,
   case when r.fold_count>0 then 'summary' else r.kind||':'||r.object_id::text end,
   r.fold_count>0,r.platform,r.rich,r.loc,r.actions,
   case when r.actions='reminder' then
     private.issue_push_action_token(r.nid,r.recipient_id,r.object_id) end
 from ready r;
end $$;
revoke all on function public.claim_push_outbox(integer) from public,anon,authenticated;
grant execute on function public.claim_push_outbox(integer) to service_role;

-- Called by the phone with the token from one reminder notification, signed in or not.
-- The token acts on that one reminder, once, as its recipient. It reads nothing back.
create function public.push_reminder_action(p_token text,p_action text)
returns text language plpgsql security definer set search_path='' as $$
declare
 t private.push_action_tokens; claims text:=current_setting('request.jwt.claims',true);
 sub text:=current_setting('request.jwt.claim.sub',true); outcome text;
begin
 if p_action is null or p_action not in ('done','snooze')
   or coalesce(p_token,'') !~ '^[0-9a-f]{64}$' then return 'invalid'; end if;
 select * into t from private.push_action_tokens
  where token_hash=extensions.digest(p_token,'sha256') for update;
 if not found or t.expires_at<=now() or private.account_deletion_pending(t.recipient_id)
  then return 'expired'; end if;
 -- Answered already, here or in the app: never complete the next occurrence by mistake.
 if t.used_at is not null or exists(select 1 from public.reminder_actions a
   where a.reminder_id=t.reminder_id and a.recipient_id=t.recipient_id
   and a.recorded_at>=t.issued_at) then return 'already'; end if;
 perform set_config('request.jwt.claim.sub',t.recipient_id::text,true);
 perform set_config('request.jwt.claims',
  jsonb_build_object('sub',t.recipient_id,'role','authenticated')::text,true);
 begin
  perform public.respond_to_reminder(t.reminder_id,p_action,'',
   case when p_action='snooze' then now()+interval '1 hour' end);
  outcome:='ok';
 exception when raise_exception then outcome:='unavailable';
 end;
 perform set_config('request.jwt.claim.sub',coalesce(sub,''),true);
 perform set_config('request.jwt.claims',coalesce(claims,''),true);
 update private.push_action_tokens set used_at=now() where token_hash=t.token_hash;
 if outcome='ok' then
  update public.space_notifications set read_at=now()
   where id=t.notification_id and recipient_id=t.recipient_id and read_at is null;
 end if;
 return outcome;
end $$;
revoke all on function public.push_reminder_action(text,text) from public,anon,authenticated;
grant execute on function public.push_reminder_action(text,text) to anon,authenticated;
