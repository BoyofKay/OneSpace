-- D221. Requires 0356 (0357 is unrelated). QA first, Production only with the owner's approval.
-- Automatic messages are watched and edited from the Command Center (owner request 24 Dec 2026):
-- words, picture, the screen a button opens and holiday dates. Test sends exist in QA only.
set local lock_timeout = '5s';

-- 1. What can be edited --------------------------------------------------------------
alter table private.promo_messages
 add column rev integer not null default 1,
 add column updated_at timestamptz,
 add column updated_by text,
 -- The screens every app version with 0356 can open (PromoMessage.screen).
 add constraint promo_target_known check(target in ('today','todo','calendar','reminders','trips',
  'occasions','activities','memories','places','counters','letters','experiences','love','space',
  'sort','feelings')),
 add constraint promo_art_known check(art ~ '^((photo:)?[a-z][a-z_-]{0,40}|upload:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$');

alter table private.promo_sends add column notification_id uuid
 references public.space_notifications(id) on delete set null;
create index promo_sends_notification on private.promo_sends(notification_id);
create index promo_sends_recent on private.promo_sends(sent_at desc);

alter table private.promo_settings
 add column changed_by text,
 add column test_user uuid references auth.users(id) on delete set null;

-- 2. Photos ----------------------------------------------------------------------------
-- Public on purpose: the same picture goes to everyone, and a phone downloads it while it
-- shows the notification. A new photo needs a name issued by the Command Center.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('onespace-promo','onespace-promo',true,614400,array['image/jpeg']);

create table private.promo_photo_tickets(
 name uuid primary key default gen_random_uuid(),
 expires_at timestamptz not null default now()+interval '5 minutes'
);
alter table private.promo_photo_tickets enable row level security;
revoke all on private.promo_photo_tickets from public,anon,authenticated;

create function public.promo_photo_ticket_open(p_file text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.promo_photo_tickets t
  where t.name::text||'.jpg'=p_file and t.expires_at>now())
$$;
revoke all on function public.promo_photo_ticket_open(text) from public,anon,authenticated;
grant execute on function public.promo_photo_ticket_open(text) to anon;

-- Insert only: a photo can never be replaced or removed through the API.
create policy "Command Center uploads a message photo" on storage.objects for insert to anon
 with check(bucket_id='onespace-promo' and public.promo_photo_ticket_open(name));

-- 3. One way to queue a message, for people and for tests ----------------------------------
create function private.promo_queue(p_user uuid,p_msg private.promo_messages,p_locale text,p_zone text,
 p_now timestamptz,p_test boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare notice uuid; popup timestamptz; ar boolean:=p_locale='ar';
begin
 popup:=case when p_msg.family='holiday' and not p_test
   then ((p_now at time zone p_zone)::date+1)::timestamp at time zone p_zone
  else p_now+interval '14 days' end;
 insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,
  object_id,headline,detail,push_title,push_body,push_due_at,created_at,promo)
 select p_user,p_user,p_user,'announcement','announcement',gen_random_uuid(),t.title,t.body,t.title,t.body,
  p_now,p_now,jsonb_build_object('art',p_msg.art,'target',p_msg.target,'cta',t.cta,'popup_until',popup)
   ||case when p_test then '{"test":true}'::jsonb else '{}'::jsonb end
 from (select case when ar then p_msg.title_ar else p_msg.title_en end as title,
  case when ar then p_msg.body_ar else p_msg.body_en end as body,
  case when ar then p_msg.cta_ar else p_msg.cta_en end as cta) t
 returning id into notice;
 insert into private.push_outbox(notification_id,device_record_id,event_at,next_attempt_at)
 select notice,q.id,p_now,p_now from (select distinct on(d.fcm_token) d.id
  from public.push_devices d where d.user_id=p_user and d.enabled
   and (p_test or private.announcements_allowed(p_user,d.platform))
  order by d.fcm_token,d.last_seen_at desc) q;
 return notice;
end $$;
revoke all on function private.promo_queue(uuid,private.promo_messages,text,text,timestamptz,boolean)
 from public,anon,authenticated;

-- As in 0356. Only the last step changed: it uses promo_queue and remembers the notification.
create or replace function private.promo_tick(p_now timestamptz default now(),p_only uuid default null)
returns integer language plpgsql security definer set search_path='' as $$
declare
 r record; msg private.promo_messages; today date; idle interval; stage_due integer;
 paired boolean; mode text; notice uuid; sent integer:=0;
begin
 if not (select enabled from private.promo_settings) then return 0; end if;
 if not pg_try_advisory_xact_lock(356,1) then return 0; end if;

 for r in
  select p.id,case when p.locale='ar' then 'ar' else 'en' end as loc,z.zone,u.created_at,
   greatest((select max(d.last_seen_at) from public.push_devices d where d.user_id=p.id),
    (select max(i.seen_at) from private.app_installations i where i.user_id=p.id),
    -- Renewed while the app is used, also with notifications and usage sharing off.
    (select max(coalesce(a.refreshed_at at time zone 'UTC',a.created_at)) from auth.sessions a
     where a.user_id=p.id)) as opened_at
  from public.profiles p
  join auth.users u on u.id=p.id
  join public.user_private_spaces s on s.owner_id=p.id
  cross join lateral (select private.promo_zone(p.id) as zone) z
  where (p_only is null or p.id=p_only)
   and u.deleted_at is null and coalesce(u.banned_until,p_now)<=p_now
   and u.created_at<p_now-interval '7 days'
   and exists(select 1 from public.push_devices d where d.user_id=p.id and d.enabled
    and private.announcements_allowed(p.id,d.platform))
   and not exists(select 1 from private.promo_sends x where x.user_id=p.id
    and (x.sent_at at time zone z.zone)::date>(p_now at time zone z.zone)::date-7)
   and not private.account_deletion_pending(p.id)
   and private.promo_hours_ok(p.id,p_now)
 loop
  today:=(p_now at time zone r.zone)::date; idle:=p_now-r.opened_at; msg:=null;
  -- The 60-day message is the last one of any kind until the person opens the app again.
  continue when exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
    where x.user_id=r.id and m.stage=60 and x.sent_at>r.opened_at);
  select true,sp.relationship_mode into paired,mode
   from public.space_members me
   join public.space_members other on other.space_id=me.space_id and other.user_id<>me.user_id
   join public.spaces sp on sp.id=me.space_id
   where me.user_id=r.id limit 1;
  paired:=coalesce(paired,false);

  select m.* into msg from private.promo_calendar c join private.promo_messages m on m.id=c.message_id
   where c.on_date=today and m.active and private.promo_audience_ok(m.audience,paired,mode)
    and private.promo_country_ok(r.id,c.countries,c.not_countries)
   order by m.id limit 1;

  if msg.id is null then
   -- A holiday in the coming week wins over an ordinary message.
   continue when exists(select 1 from private.promo_calendar c
     join private.promo_messages m on m.id=c.message_id
     where c.on_date between today+1 and today+6 and m.active
      and private.promo_audience_ok(m.audience,paired,mode)
      and private.promo_country_ok(r.id,c.countries,c.not_countries));
   continue when (select count(*) from private.promo_sends x join private.promo_messages m on m.id=x.message_id
     where x.user_id=r.id and m.family<>'holiday' and x.sent_at>p_now-interval '30 days')>=3;
   -- Not right after something from their partner. Their own reminders do not count.
   continue when exists(select 1 from public.space_notifications n where n.recipient_id=r.id
     and n.kind not in ('reminder','announcement') and n.created_at>p_now-interval '24 hours'
     and n.created_at<=p_now);

   if idle>=interval '7 days' then
    stage_due:=case when idle>=interval '60 days' then 60 when idle>=interval '30 days' then 30
     when idle>=interval '14 days' then 14 else 7 end;
    continue when exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
      where x.user_id=r.id and x.sent_at>r.opened_at and m.stage>=stage_due);
    select m.* into msg from private.promo_messages m
     where m.family='comeback' and m.stage=stage_due and m.active
      and private.promo_audience_ok(m.audience,paired,mode)
     order by (select max(x.sent_at) from private.promo_sends x
      where x.user_id=r.id and x.message_id=m.id) nulls first,random() limit 1;
   else
    continue when exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
      where x.user_id=r.id and m.family='idea'
      and (x.sent_at at time zone r.zone)::date>today-14);
    select m.* into msg from private.promo_messages m
     where m.family='idea' and m.active and private.promo_audience_ok(m.audience,paired,mode)
     order by (select max(x.sent_at) from private.promo_sends x
      where x.user_id=r.id and x.message_id=m.id) nulls first,random() limit 1;
   end if;
   continue when msg.id is null;
  end if;

  notice:=private.promo_queue(r.id,msg,r.loc,r.zone,p_now,false);
  insert into private.promo_sends(user_id,message_id,sent_at,notification_id)
   values(r.id,msg.id,p_now,notice);
  sent:=sent+1;
 end loop;
 return sent;
end $$;

-- As in 0356, except that a test skips the off switch, the hours and the person's choice.
create or replace function public.claim_push_outbox(p_limit integer default 25)
returns table(delivery_id uuid,registration_token text,notification_id uuid,title text,
 body text,tag text,summary boolean,platform text,rich boolean,locale text,
 action_set text,action_token text,cta text,art text)
language plpgsql security definer set search_path='' as $$
begin
 if auth.role() is distinct from 'service_role'
 then raise exception 'Backend service authorization required';end if;

 delete from private.push_action_tokens t where t.expires_at<now()-interval '1 day';

 update private.push_outbox o set state='dead',lease_until=null,
   last_error='Read in the app before delivery'
 from public.space_notifications n
 where n.id=o.notification_id and o.state='pending' and n.read_at is not null;

 -- The off switch also stops what is already queued. A delayed message is dropped, never
 -- sent late or at night. It stays readable in the app.
 update private.push_outbox o set state='dead',lease_until=null,
   last_error='Automatic message expired or switched off'
 from public.space_notifications n
 where n.id=o.notification_id and o.state in ('pending','leased') and n.promo is not null
   and (o.state='pending' or o.lease_until<now())
   and n.promo->>'test' is distinct from 'true'
   and (n.created_at<now()-interval '12 hours'
     or not (select s.enabled from private.promo_settings s)
     or not private.promo_hours_ok(n.recipient_id,now()));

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
          and (n.promo->>'test'='true' or private.announcements_allowed(n.recipient_id,d.platform))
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
     n.object_id,n.recipient_id,n.push_title,n.push_body,n.promo,
     case when p.locale='ar' then 'ar' else 'en' end as loc,
     case when d.rich and c.fold_count=0
       then case when n.promo is not null then 'open'
         else private.push_action_set(n.kind,n.object_kind) end end as actions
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
     private.issue_push_action_token(r.nid,r.recipient_id,r.object_id) end,
   r.promo->>'cta',r.promo->>'art'
 from ready r;
end $$;

-- As in 0356, except that an unread test may pop up while messages are paused or declined.
create or replace function private.announcement_choice(p_platform text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare who uuid:=auth.uid(); answered boolean;
begin
 if who is null then raise exception 'Sign in required'; end if;
 if p_platform is null or p_platform not in ('android','ios') then
  raise exception 'Unknown platform' using errcode='22023'; end if;
 answered:=exists(select 1 from private.announcement_consent a where a.user_id=who);
 return jsonb_build_object('enabled',private.announcements_allowed(who,p_platform),
  'popup',(private.announcements_allowed(who,p_platform) and (select s.enabled from private.promo_settings s))
   or exists(select 1 from public.space_notifications n where n.recipient_id=who and n.kind='announcement'
    and n.read_at is null and n.promo->>'test'='true'),
  'ask',not answered and (select s.enabled from private.promo_settings s)
   and exists(select 1 from auth.users u where u.id=who and u.created_at<now()-interval '1 day'));
end $$;

-- 4. The Command Center --------------------------------------------------------------------
-- Counts only. No recipient, account or token leaves the database, except the QA test account
-- the administrator typed.
create function private.promo_overview(p_qa boolean) returns jsonb
language sql stable security definer set search_path='' as $$
 with facts as materialized(
  select x.message_id,x.user_id,x.sent_at,n.read_at is not null as seen,
   exists(select 1 from private.push_outbox o where o.notification_id=x.notification_id and o.state='sent') as delivered,
   exists(select 1 from private.push_outbox o where o.notification_id=x.notification_id
    and o.state in ('pending','leased')) as waiting
  from private.promo_sends x left join public.space_notifications n on n.id=x.notification_id
  where x.sent_at>now()-interval '90 days'),
 totals as(
  select message_id,count(*) as sent,count(*) filter(where delivered) as delivered,
   count(*) filter(where seen) as seen,max(sent_at) as last_sent from facts group by message_id),
 days as(
  select (sent_at at time zone 'UTC')::date as day,message_id,count(*) as sent,
   count(*) filter(where delivered) as delivered,count(*) filter(where waiting) as waiting,
   count(*) filter(where seen) as seen
  from facts group by 1,2 order by 1 desc,2 limit 30),
 tests as(
  select n.push_title as title,n.created_at,n.read_at is not null as seen,
   exists(select 1 from private.push_outbox o where o.notification_id=n.id and o.state='sent') as delivered,
   exists(select 1 from private.push_outbox o where o.notification_id=n.id and o.state in ('pending','leased')) as waiting
  from public.space_notifications n
  where p_qa and n.recipient_id=(select s.test_user from private.promo_settings s)
   and n.kind='announcement' and n.promo->>'test'='true'
  order by n.created_at desc limit 5)
 select jsonb_build_object('enabled',s.enabled,'changed_at',s.changed_at,
  'reachable',(select count(distinct a.recipient) from private.announcement_audience('all','all','all') a),
  'messages',(select jsonb_agg(jsonb_build_object('id',m.id,'family',m.family,'stage',m.stage,
    'audience',m.audience,'target',m.target,'art',m.art,'title_en',m.title_en,'body_en',m.body_en,
    'cta_en',m.cta_en,'title_ar',m.title_ar,'body_ar',m.body_ar,'cta_ar',m.cta_ar,'active',m.active,
    'rev',m.rev,'updated_at',m.updated_at,'sent',coalesce(t.sent,0),'delivered',coalesce(t.delivered,0),
    'seen',coalesce(t.seen,0),'last_sent',t.last_sent,
    'dates',coalesce((select jsonb_agg(jsonb_build_object('on_date',c.on_date,'countries',c.countries,
      'not_countries',c.not_countries) order by c.on_date)
     from private.promo_calendar c where c.message_id=m.id and c.on_date>=current_date),'[]'::jsonb))
    order by m.family,m.stage,m.id) from private.promo_messages m left join totals t on t.message_id=m.id),
  'days',coalesce((select jsonb_agg(d) from days d),'[]'::jsonb),
  'test_email',case when p_qa then (select u.email from auth.users u where u.id=s.test_user) end,
  'tests',coalesce((select jsonb_agg(e) from tests e),'[]'::jsonb))
 from private.promo_settings s
$$;
revoke all on function private.promo_overview(boolean) from public,anon,authenticated;

create function private.promo_text(p_value text,p_max integer) returns text
language plpgsql immutable set search_path='' as $$
declare v text:=btrim(p_value);
begin
 if v is null or char_length(v) not between 1 and p_max or v ~ '[[:cntrl:]]' then
  raise exception 'Invalid message' using errcode='22023'; end if;
 return v;
end $$;
revoke all on function private.promo_text(text,integer) from public,anon,authenticated;

create function public.ops_promo_messages(p_key text,p_by text,p_environment text,p_action text,p_payload jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 here text; expected text; msg private.promo_messages; who uuid; phones integer; photo uuid;
begin
 select environment into strict here from private.mobile_ops_baseline;
 select key_sha256 into expected from private.support_ops_key where id=1;
 if here is distinct from p_environment or expected is null or length(coalesce(p_key,'')) not between 32 and 512
  or length(btrim(coalesce(p_by,''))) not between 1 and 200
  or encode(extensions.digest(p_key,'sha256'),'hex') is distinct from expected then
  raise exception 'Not allowed' using errcode='42501';
 end if;
 if p_action='overview' then
  return private.promo_overview(here='qa')||jsonb_build_object('environment',here);
 end if;
 if p_action is null or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>40000 then
  raise exception 'Invalid request' using errcode='22023'; end if;

 if p_action='switch' then
  if jsonb_typeof(p_payload->'enabled') is distinct from 'boolean' then
   raise exception 'Invalid request' using errcode='22023'; end if;
  update private.promo_settings set enabled=(p_payload->>'enabled')::boolean,changed_at=now(),changed_by=p_by
   where singleton;
  return jsonb_build_object('environment',here,'enabled',p_payload->'enabled');

 elsif p_action='photo' then
  delete from private.promo_photo_tickets where expires_at<now();
  insert into private.promo_photo_tickets default values returning name into photo;
  return jsonb_build_object('environment',here,'name',photo);

 elsif p_action='save' then
  select * into msg from private.promo_messages where id=p_payload->>'id' for update;
  if msg.id is null then raise exception 'Unknown message' using errcode='22023'; end if;
  if msg.rev is distinct from (p_payload->>'rev')::integer then
   raise exception 'Changed elsewhere' using errcode='OS003'; end if;
  if jsonb_typeof(p_payload->'active') is distinct from 'boolean'
   or p_payload->>'art' is null or p_payload->>'target' is null
   or (p_payload->>'art' like 'upload:%' and not exists(select 1 from storage.objects o
     where o.bucket_id='onespace-promo' and o.name=substr(p_payload->>'art',8)||'.jpg')) then
   raise exception 'Invalid message' using errcode='22023'; end if;
  begin
   update private.promo_messages set
    title_en=private.promo_text(p_payload->>'title_en',80),body_en=private.promo_text(p_payload->>'body_en',200),
    cta_en=private.promo_text(p_payload->>'cta_en',40),
    title_ar=private.promo_text(p_payload->>'title_ar',80),body_ar=private.promo_text(p_payload->>'body_ar',200),
    cta_ar=private.promo_text(p_payload->>'cta_ar',40),
    art=p_payload->>'art',target=p_payload->>'target',active=(p_payload->>'active')::boolean,
    rev=rev+1,updated_at=now(),updated_by=p_by
   where id=msg.id;
   -- Absent dates stay as they are. Present dates replace the coming ones; the past is history.
   if p_payload ? 'dates' then
    if msg.family<>'holiday' or jsonb_typeof(p_payload->'dates') is distinct from 'array'
     or jsonb_array_length(p_payload->'dates')>60 then
     raise exception 'Invalid dates' using errcode='22023'; end if;
    delete from private.promo_calendar where message_id=msg.id and on_date>=current_date;
    insert into private.promo_calendar(message_id,on_date,countries,not_countries)
    select msg.id,(d->>'on_date')::date,
     case when jsonb_typeof(d->'countries')='array' then array(select jsonb_array_elements_text(d->'countries')) end,
     case when jsonb_typeof(d->'not_countries')='array' then array(select jsonb_array_elements_text(d->'not_countries')) end
    from jsonb_array_elements(p_payload->'dates') d;
    if exists(select 1 from jsonb_array_elements(p_payload->'dates') d
      where (d->>'on_date')::date not between current_date and current_date+interval '11 years')
     or exists(select 1 from private.promo_calendar c where c.message_id=msg.id and c.on_date>=current_date
      and ((c.countries is not null and c.not_countries is not null)
       or cardinality(c.countries)=0 or cardinality(c.not_countries)=0
       or exists(select 1 from unnest(coalesce(c.countries,c.not_countries)) k where k !~ '^[A-Z]{2}$'))) then
     raise exception 'Invalid dates' using errcode='22023'; end if;
   end if;
  exception when check_violation or unique_violation or not_null_violation
   or invalid_datetime_format or datetime_field_overflow then
   raise exception 'Invalid message' using errcode='22023';
  end;
  return jsonb_build_object('environment',here,'id',msg.id,'rev',msg.rev+1);

 elsif p_action='test' then
  -- To one account, in QA only. It skips the hours, the weekly limit and the person's choice.
  if here<>'qa' then raise exception 'Tests are for QA' using errcode='42501'; end if;
  select * into msg from private.promo_messages where id=p_payload->>'id';
  if msg.id is null or coalesce(p_payload->>'locale','') not in ('en','ar') then
   raise exception 'Invalid request' using errcode='22023'; end if;
  select u.id into who from auth.users u where lower(u.email)=lower(btrim(p_payload->>'email'))
   and u.deleted_at is null and exists(select 1 from public.user_private_spaces s where s.owner_id=u.id);
  if who is null then raise exception 'No such account' using errcode='OS001'; end if;
  select count(distinct d.fcm_token) into phones from public.push_devices d where d.user_id=who and d.enabled;
  if phones=0 then raise exception 'No phone' using errcode='OS002'; end if;
  update private.promo_settings set test_user=who where singleton;
  perform private.promo_queue(who,msg,p_payload->>'locale','UTC',now(),true);
  return jsonb_build_object('environment',here,'id',msg.id,'phones',phones);
 end if;
 raise exception 'Invalid request' using errcode='22023';
end $$;
revoke all on function public.ops_promo_messages(text,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.ops_promo_messages(text,text,text,text,jsonb) to anon;
