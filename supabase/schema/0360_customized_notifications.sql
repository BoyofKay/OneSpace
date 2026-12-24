-- D223. Requires 0359. QA first, Production only with the owner's approval.
-- Customized notifications use the same editor as the automatic ones (owner request
-- 24 Dec 2026): both languages, a picture, a button and a pop-up. A draft reaches people
-- only after a reviewed audience and a typed confirmation, and only once.
set local lock_timeout = '5s';

alter table private.promo_messages drop constraint promo_messages_family_check;
alter table private.promo_messages
 add constraint promo_messages_family_check
  check(family in ('comeback','idea','holiday','subscription','custom')),
 add column created_at timestamptz,
 -- The sending in private.announcement_runs. Null: still a draft.
 add column run_id uuid unique,
 add column sent_on timestamptz,
 add constraint promo_custom_only check(family='custom' or (run_id is null and sent_on is null)),
 add constraint promo_custom_sent check((run_id is null)=(sent_on is null));

-- The same hours as the automatic messages: 10:00 to 20:00 where the person lives, and awake.
create function private.promo_next_ok(p_user uuid,p_at timestamptz) returns timestamptz
language sql stable security definer set search_path='' as $$
 select coalesce(case when private.promo_hours_ok(p_user,p_at) then p_at end,
  (select t from generate_series(date_trunc('hour',p_at)+interval '30 minutes',p_at+interval '36 hours',interval '30 minutes') t
   where t>p_at and private.promo_hours_ok(p_user,t) order by t limit 1),p_at+interval '1 day')
$$;
revoke all on function private.promo_next_ok(uuid,timestamptz) from public,anon,authenticated;

-- Called only by ops_promo_messages, after it checked the key and the environment.
create function private.promo_custom(p_key text,p_by text,p_here text,p_action text,p_payload jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 msg private.promo_messages; os text; lang text; ver text; people jsonb; n_devices integer; n_accounts integer;
 expires bigint; ticket text; run uuid; inserted integer;
begin
 if p_action='create' then
  if (select count(*) from private.promo_messages where family='custom' and run_id is null)>=50 then
   raise exception 'Too many drafts' using errcode='22023'; end if;
  if p_payload->>'art' like 'upload:%' and not exists(select 1 from storage.objects o
    where o.bucket_id='onespace-promo' and o.name=substr(p_payload->>'art',8)||'.jpg') then
   raise exception 'Invalid message' using errcode='22023'; end if;
  begin
   insert into private.promo_messages(id,family,audience,target,art,title_en,body_en,cta_en,title_ar,body_ar,cta_ar,
    created_at,updated_at,updated_by)
   values('custom_'||left(replace(gen_random_uuid()::text,'-',''),16),'custom','all',p_payload->>'target',p_payload->>'art',
    private.promo_text(p_payload->>'title_en',80),private.promo_text(p_payload->>'body_en',200),
    private.promo_text(p_payload->>'cta_en',40),private.promo_text(p_payload->>'title_ar',80),
    private.promo_text(p_payload->>'body_ar',200),private.promo_text(p_payload->>'cta_ar',40),now(),now(),p_by)
   returning * into msg;
  exception when check_violation or not_null_violation then
   raise exception 'Invalid message' using errcode='22023';
  end;
  return jsonb_build_object('environment',p_here,'id',msg.id,'rev',msg.rev);
 end if;

 select * into msg from private.promo_messages where id=p_payload->>'id' and family='custom' for update;
 if msg.id is null then raise exception 'Unknown message' using errcode='22023'; end if;
 if msg.run_id is not null then raise exception 'Already sent' using errcode='OS005'; end if;
 if msg.rev is distinct from (p_payload->>'rev')::integer then
  raise exception 'Changed elsewhere' using errcode='OS003'; end if;

 if p_action='discard' then
  delete from private.promo_messages where id=msg.id;
  return jsonb_build_object('environment',p_here,'id',msg.id,'rev',msg.rev);
 end if;

 os:=p_payload->>'platform'; lang:=p_payload->>'locale'; ver:=p_payload->>'version';
 if num_nonnulls(os,lang,ver)<>3 or os not in ('all','ios','android') or lang not in ('all','ar','en')
  or (ver<>'all' and ver !~ '^[0-9]{1,10}(\.[0-9]{1,10}){1,3}$') then
  raise exception 'Invalid audience' using errcode='22023'; end if;
 select coalesce(jsonb_agg(jsonb_build_array(device,recipient) order by device),'[]'::jsonb),
  count(*),count(distinct recipient) into people,n_devices,n_accounts
  from private.announcement_audience(os,lang,ver);
 expires:=case when p_action='review' then floor(extract(epoch from now()))::bigint+600
  else (p_payload->>'expires')::bigint end;
 -- The approval holds for exactly this text, audience, person and ten minutes.
 ticket:=encode(extensions.hmac(jsonb_build_array('onespace-custom-v1',p_here,p_by,msg.id,msg.rev,os,lang,ver,
  expires,people)::text,p_key,'sha256'),'hex');
 if p_action='review' then
  return jsonb_build_object('environment',p_here,'id',msg.id,'accounts',n_accounts,'devices',n_devices,
   'proof',ticket,'expires',expires);
 end if;
 if p_action is distinct from 'send' then raise exception 'Invalid request' using errcode='22023'; end if;
 if expires is null or expires<=extract(epoch from now()) or ticket is distinct from p_payload->>'proof'
  or n_devices=0 then raise exception 'Review again' using errcode='OS004'; end if;

 run:=gen_random_uuid();
 insert into private.announcement_runs(id,sent_by,title,body_digest,platform,locale,version,accounts,devices)
 values(run,p_by,msg.title_en,encode(extensions.digest(msg.id,'sha256'),'hex'),os,lang,ver,n_accounts,n_devices);
 with chosen as materialized(
  select (pair->>0)::uuid as device,(pair->>1)::uuid as recipient from jsonb_array_elements(people) pair
 ), notices as(
  insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,
   object_id,headline,detail,push_title,push_body,push_due_at,promo)
  select r.recipient,r.recipient,r.recipient,'announcement','announcement',run,t.title,t.body,t.title,t.body,
   private.promo_next_ok(r.recipient,now()),
   jsonb_build_object('art',msg.art,'target',msg.target,'cta',t.cta,'popup_until',now()+interval '14 days','family','custom')
  from (select distinct recipient from chosen) r join public.profiles p on p.id=r.recipient
  cross join lateral (select case when p.locale='ar' then msg.title_ar else msg.title_en end as title,
   case when p.locale='ar' then msg.body_ar else msg.body_en end as body,
   case when p.locale='ar' then msg.cta_ar else msg.cta_en end as cta) t
  returning id,recipient_id,push_due_at
 ), counted as(
  -- Also makes the next automatic message wait a week.
  insert into private.promo_sends(user_id,message_id,sent_at,notification_id)
  select recipient_id,msg.id,now(),id from notices
 )
 insert into private.push_outbox(notification_id,device_record_id,event_at,next_attempt_at)
 select n.id,c.device,n.push_due_at,n.push_due_at from notices n join chosen c on c.recipient=n.recipient_id;
 get diagnostics inserted=row_count;
 if inserted<>n_devices then raise exception 'Review again' using errcode='OS004'; end if;
 update private.promo_messages set run_id=run,sent_on=now() where id=msg.id;
 return jsonb_build_object('environment',p_here,'id',msg.id,'accounts',n_accounts,'queued',inserted);
end $$;
revoke all on function private.promo_custom(text,text,text,text,jsonb) from public,anon,authenticated;

-- The one message that may pop up now. Before, the app took the newest unread one, which could
-- be an automatic message while those are paused.
create function private.promo_popup(p_user uuid,p_platform text) returns uuid
language sql stable security definer set search_path='' as $$
 select n.id from public.space_notifications n
 where n.recipient_id=p_user and n.kind='announcement' and n.promo is not null and n.read_at is null
  and (n.promo->>'popup_until')::timestamptz>now()
  and (n.promo->>'test'='true'
   or (n.promo->>'service'='true' and (select s.enabled from private.promo_settings s))
   or (private.announcements_allowed(p_user,p_platform)
    and (n.promo->>'family'='custom' or (select s.enabled from private.promo_settings s))))
 order by n.created_at desc limit 1
$$;
revoke all on function private.promo_popup(uuid,text) from public,anon,authenticated;

-- Small edits to four functions of 0358 and 0359. Each must match exactly once, or nothing changes.
do $do$
declare
 e record; before text;
begin
 for e in select * from (values
  ('public.ops_promo_messages(text,text,text,text,jsonb)',
$a$ if p_action='switch' then$a$,
$b$ if p_action in ('create','discard','review','send') then
  return private.promo_custom(p_key,p_by,here,p_action,p_payload);
 elsif p_action='switch' then$b$),
  ('public.ops_promo_messages(text,text,text,text,jsonb)',
$a$  if msg.id is null then raise exception 'Unknown message' using errcode='22023'; end if;
$a$,
$b$  if msg.id is null then raise exception 'Unknown message' using errcode='22023'; end if;
  if msg.run_id is not null then raise exception 'Already sent' using errcode='OS005'; end if;
$b$),
  ('private.promo_overview(boolean)',
$a$'rev',m.rev,'updated_at',m.updated_at,$a$,
$b$'rev',m.rev,'updated_at',m.updated_at,'created_at',m.created_at,'sent_on',m.sent_on,$b$),
  ('private.promo_overview(boolean)',
$a$ select jsonb_build_object('enabled',s.enabled,$a$,
$b$ select jsonb_build_object('versions',coalesce((select jsonb_agg(v) from (select i.platform,i.version
    from private.app_installations i where i.seen_at>=now()-interval '30 days'
    group by 1,2 order by max(i.seen_at) desc limit 40) v),'[]'::jsonb),'enabled',s.enabled,$b$),
  -- A customized notification can wait for the morning. It is dropped 12 hours after that, and
  -- pausing the automatic messages does not stop it.
  ('public.claim_push_outbox(integer)',
$a$and (n.created_at<now()-interval '12 hours'
     or not (select s.enabled from private.promo_settings s)
     or not private.promo_hours_ok(n.recipient_id,now()));$a$,
$b$and (case when n.promo->>'family'='custom' then n.push_due_at<now()-interval '12 hours'
    else n.created_at<now()-interval '12 hours'
     or not (select s.enabled from private.promo_settings s)
     or not private.promo_hours_ok(n.recipient_id,now()) end);$b$),
  ('private.announcement_choice(text)',
$a$  'ask',$a$,
$b$  'popup_id',private.promo_popup(who,p_platform),
  'ask',$b$),
  ('private.announcement_choice(text)',
$a$and (n.promo->>'test'='true' or ($a$,
$b$and (n.promo->>'test'='true' or (n.promo->>'family'='custom' and (n.promo->>'popup_until')::timestamptz>now()
     and private.announcements_allowed(who,p_platform)) or ($b$)
 ) as x(fn,old,new) loop
  before:=pg_get_functiondef(e.fn::regprocedure);
  if (length(before)-length(replace(before,e.old,'')))/length(e.old)<>1 then
   raise exception 'Unexpected text in %',e.fn; end if;
  execute replace(before,e.old,e.new);
 end loop;
end $do$;
