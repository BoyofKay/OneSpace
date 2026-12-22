-- D193. Standalone for both projects. No dependency on subscription rollout.
-- Save definitions affected by this transactional migration before changing them.
-- There are no rewrites or deletes of existing notification or registration data.
set local lock_timeout = '5s';
create table private.mobile_ops_baseline (
 singleton boolean primary key default true check(singleton),
 environment text not null check(environment in ('qa','production')),
 previous_definitions jsonb not null
);
alter table private.mobile_ops_baseline enable row level security;
revoke all on private.mobile_ops_baseline from public,anon,authenticated;
insert into private.mobile_ops_baseline(environment,previous_definitions)
select case
 when command like '%https://ugwrpeduzyzrujkizqfo.supabase.co/%' then 'qa'
 when command like '%https://letcgxbnblohhfyeuigz.supabase.co/%' then 'production'
 end,jsonb_build_object(
 'claim',pg_get_functiondef('public.claim_push_outbox(integer)'::regprocedure),
 'compose',(select pg_get_triggerdef(oid) from pg_trigger
  where tgrelid='public.space_notifications'::regclass and tgname='compose_notification_text'),
 'checks',(select jsonb_object_agg(conname,pg_get_constraintdef(oid)) from pg_constraint
  where conrelid='public.space_notifications'::regclass and contype='c'))
 from cron.job where jobname='onespace-fcm-push-delivery';
do $$begin
 if not exists(select from private.mobile_ops_baseline) then raise exception 'Verify push environment';end if;
end$$;

create table private.app_installations(
 user_id uuid not null references auth.users(id) on delete cascade,
 device_id uuid not null,
 platform text not null check(platform in ('android','ios')),
 version text not null check(version ~ '^[0-9]{1,10}(\.[0-9]{1,10}){1,3}$'),
 build text not null check(build ~ '^[0-9]{1,10}(\.[0-9]{1,10}){0,2}$'),
 seen_at timestamptz not null default now(),
 primary key(user_id,device_id)
);
create index app_installations_seen on private.app_installations(seen_at);
create table private.announcement_consent(
 user_id uuid primary key references auth.users(id) on delete cascade,
 granted_at timestamptz not null default now()
);
-- No recipient list or device identifiers retained in campaign history.
create table private.announcement_runs(
 id uuid primary key, sent_by text not null, created_at timestamptz not null default now(),
 title text not null, body_digest text not null, platform text not null, locale text not null,
 version text not null, accounts integer not null, devices integer not null
);
create index announcement_runs_date on private.announcement_runs(created_at desc);
alter table private.app_installations enable row level security;
alter table private.announcement_consent enable row level security;
alter table private.announcement_runs enable row level security;
revoke all on private.app_installations,private.announcement_consent,private.announcement_runs
 from public,anon,authenticated;

select cron.schedule('onespace-mobile-report-expiry','47 4 * * *',
 $job$delete from private.app_installations where seen_at<now()-interval '180 days';
 delete from private.announcement_runs where created_at<now()-interval '180 days';$job$);

create function private.update_installation(p_device_id uuid,p_platform text,p_version text,p_build text)
returns void language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 if who is null or p_device_id is null then raise exception 'Sign in required';end if;
 if num_nonnulls(p_platform,p_version,p_build)=0 then
   delete from private.app_installations where user_id=who and device_id=p_device_id;
   return;
 end if;
 perform pg_advisory_xact_lock(hashtextextended(who::text,352));
 if (select count(*) from private.app_installations where user_id=who and device_id<>p_device_id)>=50
  then raise exception 'Installation limit reached';end if;
 insert into private.app_installations as i(user_id,device_id,platform,version,build)
 values(who,p_device_id,p_platform,p_version,p_build)
 on conflict(user_id,device_id) do update set platform=excluded.platform,
 version=excluded.version,build=excluded.build,seen_at=now()
 where (i.version,i.build,i.platform) is distinct from (excluded.version,excluded.build,excluded.platform)
 or i.seen_at<now()-interval '15 minutes';
end$$;
create function public.report_app_version(p_device_id uuid,p_platform text,p_version text,p_build text)
returns void language sql security invoker set search_path='' as $$
 select private.update_installation(p_device_id,p_platform,p_version,p_build)
$$;
create function public.clear_app_version(p_device_id uuid)
returns void language sql security invoker set search_path='' as $$
 select private.update_installation(p_device_id,null,null,null)
$$;
create function private.announcement_preference(p_enabled boolean)
returns boolean language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 if who is null then raise exception 'Sign in required';end if;
 if p_enabled is true then
   insert into private.announcement_consent(user_id) values(who) on conflict do nothing;
 elsif p_enabled is false then
   delete from private.announcement_consent where user_id=who;
   update private.push_outbox o set state='dead',lease_until=null,last_error='Announcements disabled'
    from public.space_notifications n where o.notification_id=n.id and n.recipient_id=who
    and n.kind='announcement' and o.state='pending';
 end if;
 return exists(select from private.announcement_consent where user_id=who);
end$$;
create function public.get_announcement_consent()
returns boolean language sql security invoker set search_path='' as $$
 select private.announcement_preference(null)
$$;
create function public.set_announcement_consent(p_enabled boolean)
returns boolean language sql security invoker set search_path='' as $$
 select private.announcement_preference(p_enabled)
$$;
revoke all on function private.update_installation(uuid,text,text,text),private.announcement_preference(boolean),
 public.report_app_version(uuid,text,text,text),public.clear_app_version(uuid),
 public.get_announcement_consent(),public.set_announcement_consent(boolean) from public,anon,authenticated;
grant execute on function private.update_installation(uuid,text,text,text),private.announcement_preference(boolean),
 public.report_app_version(uuid,text,text,text),public.clear_app_version(uuid),
 public.get_announcement_consent(),public.set_announcement_consent(boolean) to authenticated;

-- Preserve account-only scope. Clients retain UPDATE(read_at) and cannot compose notices.
alter table public.space_notifications
 drop constraint qa_private_notification_owner,drop constraint space_notifications_kind_check,
 drop constraint space_notifications_object_kind_check,
 add constraint qa_private_notification_owner check(private_space_id is null or
 (private_space_id=recipient_id and actor_id=recipient_id and
 ((kind='reminder' and object_kind='reminder') or (kind='announcement' and object_kind='announcement')))) not valid,
 add constraint space_notifications_kind_check check(kind in
 ('mention','reply','letter','event','gesture','reminder','checkin_request','checkin_response',
 'checkin_shared','experience_suggestion','experience_comment','trip_suggestion','trip_message',
 'trip_document','occasion_shared','scrapbook_invite','message','created','change','joined','announcement')) not valid,
 add constraint space_notifications_object_kind_check check(object_kind in
 ('activity','letter','calendar','gesture','note','checkin','checkin_request','experience',
 'trip','occasion','task','reminder','scrapbook','memory','space','place','counter','announcement')) not valid,
 add constraint announcements_are_private check(
 (kind<>'announcement' and object_kind<>'announcement') or
 (kind='announcement' and object_kind='announcement' and space_id is null and private_space_id is not null)) not valid;
create policy "Only the recipient sees a OneSpace announcement" on public.space_notifications
 for select to authenticated using (kind='announcement' and object_kind='announcement' and space_id is null
 and recipient_id=(select auth.uid()) and private_space_id=(select auth.uid()) and actor_id=(select auth.uid()));
-- Keep each project's existing localized composer. Announcement text is supplied by the admin.
drop trigger compose_notification_text on public.space_notifications;
create trigger compose_notification_text before insert or update on public.space_notifications
 for each row when (new.kind<>'announcement') execute function private.compose_notification_text();

-- Same service-role claim contract. Recheck consent at delivery, including after quiet hours.
CREATE OR REPLACE FUNCTION public.claim_push_outbox(p_limit integer DEFAULT 25)
 RETURNS TABLE(delivery_id uuid, registration_token text, notification_id uuid, title text, body text, tag text, summary boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.role() is distinct from 'service_role'
 then raise exception 'Backend service authorization required';end if;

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
     and (
       (n.private_space_id=n.recipient_id and n.space_id is null
        and n.actor_id=n.recipient_id and (
         (n.kind='reminder' and n.object_kind='reminder')
         or (n.kind='announcement' and n.object_kind='announcement' and n.read_at is null
          and exists (select 1 from private.announcement_consent a where a.user_id=n.recipient_id)
          and not exists (select 1 from public.account_deletion_requests x
                          where x.user_id=n.recipient_id and x.cancelled_at is null))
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
 )
 select c.id,d.fcm_token,c.notification_id,
   case when c.fold_count>0 then
     case when coalesce(p.locale,'en')='ar' then 'أثناء نومك' else 'While you were asleep' end
     else coalesce(n.push_title,'OneSpace') end,
   case when c.fold_count>0 then
     (c.fold_count+1)::text||case when coalesce(p.locale,'en')='ar'
       then ' تحديثات · آخرها: ' else ' updates · latest: ' end||coalesce(n.push_title,'')
     else coalesce(n.push_body,'') end,
   case when c.fold_count>0 then 'summary' else n.kind||':'||n.object_id::text end,
   c.fold_count>0
 from claimed c
 join public.push_devices d on d.id=c.device_record_id
 join public.space_notifications n on n.id=c.notification_id
 left join public.profiles p on p.id=n.recipient_id;
end $function$
;
revoke all on function public.claim_push_outbox(integer) from public,anon,authenticated;
grant execute on function public.claim_push_outbox(integer) to service_role;

-- Older releases report a version through usage events. Show those accounts separately
-- from the installation census. A fallback like "dev" is not a release number.
create function private.mobile_overview() returns jsonb
language sql stable security invoker set search_path='' as $$
 with devices as (
  select distinct on (device_id) platform,version,build,seen_at
  from private.app_installations where seen_at>=now()-interval '30 days'
  order by device_id,seen_at desc
 ), versions as (
  select platform,version,build,count(*) as total,max(seen_at) as last_seen
  from devices group by 1,2,3 order by last_seen desc
 ), latest as (
  select distinct on(user_id,platform) platform,case
   when app_version ~ '^[0-9]{1,10}(\.[0-9]{1,10}){1,3}(-qa)?(\+[0-9]{1,10})?$'
    then app_version else null end as version, at
  from private.app_events where at>=now()-interval '30 days' and platform in ('android','ios')
  order by user_id,platform,at desc,id desc
 ), accounts as (
  select platform,version,count(*) as total,max(at) as last_seen
  from latest group by 1,2 order by last_seen desc
 ), history as (
  select r.id,r.title,r.platform,r.locale,r.version,r.created_at,r.accounts,r.devices,
   count(*) filter(where o.state='sent') as accepted,
   count(*) filter(where o.state in ('pending','leased')) as waiting,
   count(*) filter(where o.state='dead') as stopped
  from (select * from private.announcement_runs order by created_at desc limit 20) r
  left join public.space_notifications n on n.kind='announcement' and n.object_id=r.id
  left join private.push_outbox o on o.notification_id=n.id
  group by r.id,r.title,r.platform,r.locale,r.version,r.created_at,r.accounts,r.devices
  order by r.created_at desc
 )
 select jsonb_build_object(
  'installations',coalesce((select jsonb_agg(v) from versions v),'[]'::jsonb),
  'accounts',coalesce((select jsonb_agg(a) from accounts a),'[]'::jsonb),
  'history',coalesce((select jsonb_agg(h) from history h),'[]'::jsonb),
  'opted_in',(select count(*) from private.announcement_consent))
$$;
revoke all on function private.mobile_overview() from public,anon,authenticated;

-- Restrict to registered devices, independent explicit consent and active accounts.
-- Never infer a device's installed version from an account-level usage event.
create function private.announcement_audience(p_platform text,p_locale text,p_version text)
returns table(device uuid,recipient uuid)
language sql stable security invoker set search_path='' as $$
 select distinct on(d.fcm_token) d.id,d.user_id
 from public.push_devices d
 join private.announcement_consent a on a.user_id=d.user_id
 join public.user_private_spaces s on s.owner_id=d.user_id
 join public.profiles p on p.id=d.user_id
 join auth.users u on u.id=d.user_id
 where d.enabled and u.deleted_at is null and coalesce(u.banned_until,now())<=now()
 and not exists(select from public.account_deletion_requests x
   where x.user_id=d.user_id and x.cancelled_at is null)
 and (p_platform='all' or d.platform=p_platform)
 and (p_locale='all' or (case when p.locale='ar' then 'ar' else 'en' end)=p_locale)
 and (p_version='all' or exists(select from private.app_installations i
   where i.user_id=d.user_id and i.device_id=d.device_id and i.platform=d.platform
   and i.version=p_version and i.seen_at>=now()-interval '30 days'))
 order by d.fcm_token,d.last_seen_at desc,d.id
$$;
revoke all on function private.announcement_audience(text,text,text) from public,anon,authenticated;

-- One server-side administrative credential per project, as for support operations.
-- A preview is read-only. Queueing requires a fresh approval bound to the exact message,
-- project, recipient set, administrator and request ID. No raw device data leaves the RPC.
create function public.ops_mobile_outreach(p_key text,p_by text,p_environment text,p_action text,p_payload jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 target text; expected text; run_id uuid; heading text; message text; os text; lang text; ver text;
 audience jsonb; n_devices integer; n_accounts integer; ticket text; expires bigint; inserted integer;
 fingerprint text;
begin
 select environment into strict target from private.mobile_ops_baseline;
 select key_sha256 into expected from private.support_ops_key where id=1;
 if target is distinct from p_environment or expected is null or length(coalesce(p_key,'')) not between 32 and 512
 or length(btrim(coalesce(p_by,''))) not between 1 and 200
 or encode(extensions.digest(p_key,'sha256'),'hex') is distinct from expected then
  raise exception 'Not allowed' using errcode='42501';
 end if;
 if p_action='overview' then
   return private.mobile_overview()||jsonb_build_object('environment',target);
 end if;
 if p_action is null or p_action not in ('preview','send') or jsonb_typeof(p_payload) is distinct from 'object'
 or octet_length(p_payload::text)>5000 then raise exception 'Invalid announcement' using errcode='22023'; end if;
 run_id:=(p_payload->>'id')::uuid;
 heading:=btrim(p_payload->>'title'); message:=btrim(p_payload->>'body');
 os:=p_payload->>'platform'; lang:=p_payload->>'locale'; ver:=p_payload->>'version';
 if num_nonnulls(run_id,heading,message,os,lang,ver)<>6 or os not in ('all','ios','android')
 or lang not in ('all','ar','en') or (ver<>'all' and ver !~ '^[0-9]{1,10}(\.[0-9]{1,10}){1,3}$')
 or length(heading) not between 1 and 80 or length(message) not between 1 and 200
 or (heading||message) ~ '[[:cntrl:]]' then
   raise exception 'Invalid announcement' using errcode='22023';
 end if;
 if p_action='send' then
   perform pg_advisory_xact_lock(352,1);
   if exists(select from private.announcement_runs where id=run_id) then
    raise exception 'Already queued' using errcode='23505';
   end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_array(device,recipient) order by device),'[]'::jsonb),
  count(*),count(distinct recipient) into audience,n_devices,n_accounts
 from private.announcement_audience(os,lang,ver);
 expires:=case when p_action='preview' then floor(extract(epoch from now()))::bigint+600
    else (p_payload->>'expires')::bigint end;
 ticket:=encode(extensions.hmac(jsonb_build_array('onespace-approve-v1',target,p_by,run_id,heading,message,
   os,lang,ver,expires,audience)::text,p_key,'sha256'),'hex');
 if p_action='preview' then
   return jsonb_build_object('environment',target,'accounts',n_accounts,'devices',n_devices,
    'id',run_id,'proof',ticket,'expires',expires);
 end if;
 if expires is null or expires<=extract(epoch from now()) or ticket is distinct from p_payload->>'proof'
 or n_devices=0 then raise exception 'Preview again' using errcode='40001';end if;
 fingerprint:=encode(extensions.digest(jsonb_build_array(heading,message)::text,'sha256'),'hex');
 if exists(select from private.announcement_runs where body_digest=fingerprint and platform=os
   and locale=lang and version=ver and created_at>now()-interval '5 minutes') then
   raise exception 'Already queued' using errcode='23505';
 end if;
 insert into private.announcement_runs(id,sent_by,title,body_digest,platform,locale,version,accounts,devices)
 values(run_id,p_by,heading,fingerprint,os,lang,ver,n_accounts,n_devices);
 -- The ordinary queue trigger only handles reminders and shared-space changes.
 -- Add precisely the reviewed devices, respecting quiet hours without folding in personal alerts.
 with chosen as materialized (
  select (pair->>0)::uuid as device,(pair->>1)::uuid as recipient from jsonb_array_elements(audience) pair
 ), notices as (
  insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,
   object_id,headline,detail,push_title,push_body,push_due_at)
  select recipient,recipient,recipient,'announcement','announcement',run_id,heading,message,heading,message,
    coalesce(private.reminder_quiet_until(recipient,now()),now())
  from (select distinct recipient from chosen) r
  returning id,recipient_id,push_due_at
 )
 insert into private.push_outbox(notification_id,device_record_id,event_at,next_attempt_at)
 select n.id,c.device,n.push_due_at,n.push_due_at from notices n join chosen c on c.recipient=n.recipient_id;
 get diagnostics inserted=row_count;
 if inserted<>n_devices then raise exception 'Preview again' using errcode='40001';end if;
 return jsonb_build_object('environment',target,'id',run_id,'queued',inserted,'accounts',n_accounts);
end$$;
revoke all on function public.ops_mobile_outreach(text,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.ops_mobile_outreach(text,text,text,text,jsonb) to anon;
