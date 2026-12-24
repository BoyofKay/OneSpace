-- D222. Requires 0348, 0350, 0351, 0357 and 0358. QA first, Production only with the owner's approval.
-- Automatic messages when a free period, a Founder year or a subscription ends (owner request 24 Dec 2026).
--  * Nobody gets one while subscriptions are off for them ('disabled').
--  * A plan that renews by itself is never announced: the stores do that.
--  * Notices about a person's own access go out even with "News and ideas" off. The two later
--    invitations to come back follow that switch and the one-a-week limit.
--  * The master switch, the 10:00-20:00 window and the Command Center cover all of them.
set local lock_timeout = '5s';

-- 1. The messages. {date} becomes the day the access ends.
alter table private.promo_messages drop constraint promo_messages_family_check;
alter table private.promo_messages
 add column service boolean not null default false,
 add constraint promo_messages_family_check check(family in ('comeback','idea','holiday','subscription')),
 drop constraint promo_target_known,
 add constraint promo_target_known check(target in ('today','todo','calendar','reminders','trips',
  'occasions','activities','memories','places','counters','letters','experiences','love','space',
  'sort','feelings','subscription')),
 add constraint promo_date_only check(
  case when family='subscription' then replace(title_en||body_en||title_ar||body_ar,'{date}','')||cta_en||cta_ar
   else title_en||body_en||title_ar||body_ar||cta_en||cta_ar end !~ '[{}]');

insert into private.promo_messages(id,family,audience,target,art,service,
 title_en,body_en,cta_en,title_ar,body_ar,cta_ar) values
 ('sub_1_trial_soon','subscription','all','subscription','counters',true,'Your free period ends on {date}','Everything you saved stays with you. From then on, a plan lets you keep adding new things.','See plans','تنتهي فترتك المجانية في {date}','كل ما حفظته يبقى معك. وبعدها يتيح لك الاشتراك مواصلة إضافة الجديد.','شاهد الاشتراكات'),
 ('sub_2_founder_month','subscription','all','subscription','medal',true,'Your Founder year ends on {date}','Thank you for being here from the start. After that, a plan lets you keep adding new things.','See plans','تنتهي سنة المؤسسين في {date}','شكرًا لوجودك معنا منذ البداية. وبعدها يتيح لك الاشتراك مواصلة إضافة الجديد.','شاهد الاشتراكات'),
 ('sub_3_founder_soon','subscription','all','subscription','medal',true,'A few days left in your Founder year','It ends on {date}. Everything you saved stays, and you can choose a plan then.','See plans','بقيت أيام قليلة من سنة المؤسسين','تنتهي في {date}. كل ما حفظته يبقى، ويمكنك اختيار اشتراك حينها.','شاهد الاشتراكات'),
 ('sub_4_plan_soon','subscription','all','subscription','counters',true,'Your subscription ends on {date}','Renewal is off. Turn it on again to keep adding new things.','Open Subscription','ينتهي اشتراكك في {date}','التجديد متوقف. أعد تشغيله لتواصل إضافة الجديد.','افتح الاشتراك'),
 ('sub_5_ended','subscription','all','subscription','lock',true,'Adding new items is paused','You can still open and edit everything you saved. Choose a plan to add more.','See plans','توقفت إضافة عناصر جديدة','ما زال بإمكانك فتح كل ما حفظته وتعديله. اختر اشتراكًا لتضيف المزيد.','شاهد الاشتراكات'),
 ('sub_6_week_after','subscription','all','subscription','morning',false,'Ready to add something new?','Your space is as you left it. Pick a plan when it suits you.','See plans','هل تود إضافة شيء جديد؟','مساحتك كما تركتها. اختر اشتراكًا في الوقت الذي يناسبك.','شاهد الاشتراكات'),
 ('sub_7_month_after','subscription','all','subscription','memories',false,'Everything you saved is still here','Continue whenever you like, with a monthly or a yearly plan.','See plans','كل ما حفظته ما زال هنا','تابع متى شئت باشتراك شهري أو سنوي.','شاهد الاشتراكات');

create function private.promo_date(p_at timestamptz,p_zone text,p_locale text) returns text
language sql stable set search_path='' as $$
 select extract(day from d)::int||' '||(case when p_locale='ar' then
   array['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر']
  else array['January','February','March','April','May','June','July','August','September','October','November','December']
  end)[extract(month from d)::int]
 from (select p_at at time zone p_zone as d) x
$$;
revoke all on function private.promo_date(timestamptz,text,text) from public,anon,authenticated;

-- 2. What access a person last had. Needed because a partner's plan can end or be unlinked, and
-- then the person's own dates say nothing about today.
create table private.subscription_watch(
 user_id uuid primary key references auth.users(id) on delete cascade,
 state text not null,
 ends_at timestamptz,
 auto_renew boolean not null default false,
 ended_at timestamptz,
 told text[] not null default '{}',
 checked_at timestamptz not null default now()
);
alter table private.subscription_watch enable row level security;
revoke all on private.subscription_watch from public,anon,authenticated;

-- As in 0358, plus {date}, and notices that do not depend on "News and ideas".
drop function private.promo_queue(uuid,private.promo_messages,text,text,timestamptz,boolean);
create function private.promo_queue(p_user uuid,p_msg private.promo_messages,p_locale text,p_zone text,
 p_now timestamptz,p_test boolean,p_about timestamptz default null) returns uuid
language plpgsql security definer set search_path='' as $$
declare notice uuid; popup timestamptz; ar boolean:=p_locale='ar';
 about text:=private.promo_date(coalesce(p_about,p_now+interval '3 days'),p_zone,p_locale);
begin
 popup:=case when p_msg.family='holiday' and not p_test
   then ((p_now at time zone p_zone)::date+1)::timestamp at time zone p_zone
  when p_about>p_now and not p_test then p_about
  else p_now+interval '14 days' end;
 insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,
  object_id,headline,detail,push_title,push_body,push_due_at,created_at,promo)
 select p_user,p_user,p_user,'announcement','announcement',gen_random_uuid(),t.title,t.body,t.title,t.body,
  p_now,p_now,jsonb_build_object('art',p_msg.art,'target',p_msg.target,'cta',t.cta,'popup_until',popup)
   ||case when p_test then '{"test":true}'::jsonb else '{}'::jsonb end
   ||case when p_msg.family='subscription' then jsonb_build_object('family','subscription','service',p_msg.service)
    else '{}'::jsonb end
 from (select replace(case when ar then p_msg.title_ar else p_msg.title_en end,'{date}',about) as title,
  replace(case when ar then p_msg.body_ar else p_msg.body_en end,'{date}',about) as body,
  case when ar then p_msg.cta_ar else p_msg.cta_en end as cta) t
 returning id into notice;
 insert into private.push_outbox(notification_id,device_record_id,event_at,next_attempt_at)
 select notice,q.id,p_now,p_now from (select distinct on(d.fcm_token) d.id
  from public.push_devices d where d.user_id=p_user and d.enabled
   and (p_test or p_msg.service or private.announcements_allowed(p_user,d.platform))
  order by d.fcm_token,d.last_seen_at desc) q;
 return notice;
end $$;
revoke all on function private.promo_queue(uuid,private.promo_messages,text,text,timestamptz,boolean,timestamptz)
 from public,anon,authenticated;

-- True when a linked partner's plan or Founder year carries on after p_until.
create function private.partner_covers(p_user uuid,p_until timestamptz) returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce((select o->>'state' in ('active','founder')
   and ((o->>'ends_at')::timestamptz>p_until or (o->>'auto_renew')::boolean)
  from (select private.own_subscription(b.user_id) as o from public.space_members a
   join public.space_members b on b.space_id=a.space_id and b.user_id<>a.user_id
   join public.spaces s on s.id=a.space_id
   where a.user_id=p_user and s.personal_owner is null
    and (select count(*) from public.space_members m where m.space_id=a.space_id)=2 limit 1) x),false)
$$;
revoke all on function private.partner_covers(uuid,timestamptz) from public,anon,authenticated;

-- After the 60-day message nothing invites a person back until they open the app (D219).
create function private.promo_silenced(p_user uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
  where x.user_id=p_user and m.stage=60 and x.sent_at>coalesce(greatest(
   (select max(d.last_seen_at) from public.push_devices d where d.user_id=p_user),
   (select max(i.seen_at) from private.app_installations i where i.user_id=p_user),
   (select max(coalesce(a.refreshed_at at time zone 'UTC',a.created_at)) from auth.sessions a
    where a.user_id=p_user)),'-infinity'))
$$;
revoke all on function private.promo_silenced(uuid) from public,anon,authenticated;

-- 3. The hourly check. p_only exists for tests.
create function private.subscription_notice_tick(p_only uuid default null) returns integer
language plpgsql security definer set search_path='' as $$
declare
 r record; st jsonb; w private.subscription_watch; msg private.promo_messages;
 key text; ends timestamptz; renew boolean; paid timestamptz; about timestamptz; days integer; notice uuid; sent integer:=0;
begin
 if not (select s.enabled from private.promo_settings s) then return 0; end if;
 if not pg_try_advisory_xact_lock(359,1) then return 0; end if;
 for r in
  select p.id,case when p.locale='ar' then 'ar' else 'en' end as loc,private.promo_zone(p.id) as zone
  from public.profiles p join auth.users u on u.id=p.id
  join public.user_private_spaces s on s.owner_id=p.id
  left join private.subscription_watch k on k.user_id=p.id
  where (p_only is null or p.id=p_only)
   and u.deleted_at is null and coalesce(u.banned_until,now())<=now()
   and not private.account_deletion_pending(p.id)
   -- Far from an end, one look a day is enough.
   and (p_only is not null or k.user_id is null or k.ended_at is not null
    or k.ends_at<now()+interval '4 days' or k.checked_at<now()-interval '20 hours')
   -- Long after an end there is nothing more to say, only a new plan to notice.
   and (p_only is not null or k.ended_at is null or k.ended_at>now()-interval '45 days'
    or k.checked_at<now()-interval '20 hours')
 loop
  st:=private.subscription_status(r.id); key:=null; msg:=null;
  ends:=(st->>'ends_at')::timestamptz; renew:=coalesce((st->>'auto_renew')::boolean,false);
  select * into w from private.subscription_watch where user_id=r.id;
  if st->>'state'='disabled' then
   delete from private.subscription_watch where user_id=r.id;
   continue;
  elsif st->>'state'<>'expired' then
   if w.user_id is null or w.ended_at is not null or w.state<>st->>'state' or w.ends_at is distinct from ends
     or w.auto_renew<>renew then
    -- New access, or renewal was switched. Older notices are no longer true.
    update public.space_notifications n set read_at=now() where n.recipient_id=r.id
     and n.kind='announcement' and n.read_at is null and n.promo->>'family'='subscription'
     and n.promo->>'test' is distinct from 'true';
    insert into private.subscription_watch(user_id,state,ends_at,auto_renew) values(r.id,st->>'state',ends,renew)
    on conflict(user_id) do update set state=excluded.state,ends_at=excluded.ends_at,
     auto_renew=excluded.auto_renew,ended_at=null,told='{}',checked_at=now()
    returning * into w;
   else
    update private.subscription_watch set checked_at=now() where user_id=r.id;
   end if;
   about:=ends;
   days:=(ends at time zone r.zone)::date-(now() at time zone r.zone)::date;
   key:=case
    when st->>'state'='trial' and days between 0 and 3 then 'sub_1_trial_soon'
    when st->>'state'='founder' and days between 0 and 3 then 'sub_3_founder_soon'
    when st->>'state'='founder' and days between 15 and 30 then 'sub_2_founder_month'
    when st->>'state'='active' and not renew and days between 0 and 3 then 'sub_4_plan_soon' end;
   -- Nothing stops for someone whose partner's access carries on.
   if key is not null and private.partner_covers(r.id,ends) then key:=null; end if;
  else
   if w.user_id is null then
    -- First look at an ended account: a paid plan may have ended after the free period did.
    select max(x.ends_at) into paid from private.subscription_receipts x where x.user_id=r.id and x.ends_at<=now();
    insert into private.subscription_watch(user_id,state,ends_at,ended_at)
     values(r.id,case when paid>ends then 'active' else 'expired' end,greatest(ends,paid),greatest(ends,paid)) returning * into w;
   elsif w.ended_at is null then
    update private.subscription_watch set ended_at=least(coalesce(ends_at,now()),now()),checked_at=now()
     where user_id=r.id returning * into w;
   else
    update private.subscription_watch set checked_at=now() where user_id=r.id;
   end if;
   about:=w.ended_at;
   days:=(now() at time zone r.zone)::date-(w.ended_at at time zone r.zone)::date;
   -- A store can confirm a renewal some hours late, so a paid plan gets a day before "ended".
   key:=case
    when days between 0 and 3 and (w.state not in ('active','partner') or w.ended_at<now()-interval '24 hours') then 'sub_5_ended'
    when days between 7 and 13 then 'sub_6_week_after'
    when days between 30 and 44 then 'sub_7_month_after' end;
  end if;

  continue when key is null or key=any(w.told) or not private.promo_hours_ok(r.id,now());
  select * into msg from private.promo_messages m where m.id=key and m.active;
  continue when msg.id is null or not exists(select 1 from public.push_devices d where d.user_id=r.id and d.enabled
   and (msg.service or private.announcements_allowed(r.id,d.platform)));
  continue when not msg.service and (private.promo_silenced(r.id) or exists(select 1 from private.promo_sends x
   where x.user_id=r.id and x.sent_at>now()-interval '7 days'));
  notice:=private.promo_queue(r.id,msg,r.loc,r.zone,now(),false,about);
  insert into private.promo_sends(user_id,message_id,sent_at,notification_id) values(r.id,msg.id,now(),notice);
  update private.subscription_watch set told=array_append(told,key) where user_id=r.id;
  sent:=sent+1;
 end loop;
 return sent;
end $$;
revoke all on function private.subscription_notice_tick(uuid) from public,anon,authenticated;

-- As in 0358, except that people whose access ended are left out.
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
  -- These messages invite people to add something, which an ended subscription does not allow.
  continue when private.subscription_status(r.id)->>'state'='expired';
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

-- As in 0358, except that notices about a person's own access do not depend on "News and ideas".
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
          and (n.promo->>'test'='true' or n.promo->>'service'='true'
           or private.announcements_allowed(n.recipient_id,d.platform))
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

-- As in 0358, except that an unread notice about a person's own access may also pop up.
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
    and n.read_at is null and (n.promo->>'test'='true' or (n.promo->>'service'='true'
     and (n.promo->>'popup_until')::timestamptz>now() and (select s.enabled from private.promo_settings s)))),
  'ask',not answered and (select s.enabled from private.promo_settings s)
   and exists(select 1 from auth.users u where u.id=who and u.created_at<now()-interval '1 day'));
end $$;

-- As in 0356, except that a "no" leaves a waiting notice about the person's own access alone.
create or replace function private.announcement_preference(p_enabled boolean)
returns boolean language plpgsql security definer set search_path='' as $$
declare who uuid:=auth.uid();
begin
 if who is null then raise exception 'Sign in required';end if;
 if p_enabled is not null then
   insert into private.announcement_consent(user_id,enabled) values(who,p_enabled)
   on conflict(user_id) do update set enabled=excluded.enabled,granted_at=now()
    where private.announcement_consent.enabled is distinct from excluded.enabled;
 end if;
 if p_enabled is false then
   update private.push_outbox o set state='dead',lease_until=null,last_error='Announcements disabled'
    from public.space_notifications n where o.notification_id=n.id and n.recipient_id=who
    and n.kind='announcement' and o.state='pending'
    and n.promo->>'service' is distinct from 'true';
 end if;
 return coalesce((select a.enabled from private.announcement_consent a where a.user_id=who),
  exists(select 1 from public.push_devices d where d.user_id=who and d.enabled
   and private.announcements_allowed(who,d.platform)));
end$$;

select cron.schedule('onespace-subscription-notices','33 * * * *','select private.subscription_notice_tick();');
