-- D224. Requires 0360. QA first, Production only with the owner's approval.
-- One paginated history of everything sent, and removing a customized notification from the
-- list without touching that history (owner request 24 Dec 2026).
set local lock_timeout = '5s';

alter table private.promo_messages
 add column removed_on timestamptz,
 -- A draft is really deleted. Only a sent one is hidden, because its results refer to it.
 add constraint promo_removed_sent check(removed_on is null or run_id is not null);

-- The history finds the people of one sending by it. Small: only customized notifications are in it.
create index space_notifications_announcement on public.space_notifications(object_id) where kind='announcement';

-- Ten rows a page, newest first, 180 days. Automatic messages are grouped by message and UTC day,
-- customized ones are one row per sending. Every number counts people, never devices or names.
create function private.promo_history(p_page integer) returns jsonb
language sql stable security definer set search_path='' as $$
 with automatic as materialized(
  select x.message_id,(x.sent_at at time zone 'UTC')::date as day,max(x.sent_at) as at,count(*) as people,
   count(*) filter(where o.waiting) as waiting,count(*) filter(where o.sent and not o.waiting) as delivered,
   count(*) filter(where n.read_at is not null) as seen
  from private.promo_sends x
  join private.promo_messages m on m.id=x.message_id and m.family<>'custom'
  left join public.space_notifications n on n.id=x.notification_id
  left join lateral (select coalesce(bool_or(b.state in ('pending','leased')),false) as waiting,
    coalesce(bool_or(b.state='sent'),false) as sent
   from private.push_outbox b where b.notification_id=x.notification_id) o on true
  where x.sent_at>now()-interval '180 days' group by 1,2),
 listed as(
  select a.message_id||':'||a.day as id,m.family,m.title_en as title,a.at,a.people,null::integer as devices,
   null::text as platform,null::text as locale,null::text as version,a.waiting,a.delivered,a.seen
  from automatic a join private.promo_messages m on m.id=a.message_id
  union all
  select r.id::text,'custom',r.title,r.created_at,r.accounts,r.devices,r.platform,r.locale,r.version,null,null,null
  from private.announcement_runs r where r.created_at>now()-interval '180 days'),
 page as(select * from listed order by at desc,id limit 10 offset (p_page-1)*10)
 -- The results of a sending are counted only for the page that is shown.
 select jsonb_build_object('page',p_page,'total',(select count(*) from listed),'rows',coalesce((
  select jsonb_agg(jsonb_build_object('id',p.id,'family',p.family,'title',p.title,'at',p.at,'people',p.people,
    'devices',p.devices,'platform',p.platform,'locale',p.locale,'version',p.version,
    'waiting',coalesce(p.waiting,c.waiting,0),'delivered',coalesce(p.delivered,c.delivered,0),
    'seen',coalesce(p.seen,c.seen,0)) order by p.at desc,p.id)
  from page p left join lateral (
   select count(*) filter(where q.waiting) as waiting,count(*) filter(where q.sent and not q.waiting) as delivered,
    count(*) filter(where q.read) as seen
   from (select n.read_at is not null as read,
     exists(select 1 from private.push_outbox b where b.notification_id=n.id and b.state in ('pending','leased')) as waiting,
     exists(select 1 from private.push_outbox b where b.notification_id=n.id and b.state='sent') as sent
    from private.announcement_runs r
    join public.space_notifications n on n.kind='announcement' and n.object_id=r.id
    where p.family='custom' and r.id::text=p.id) q) c on true),'[]'::jsonb))
$$;
revoke all on function private.promo_history(integer) from public,anon,authenticated;

-- Small edits to three functions of 0358 to 0360. Each must match exactly once, or nothing changes.
do $do$
declare e record; before text;
begin
 for e in select * from (values
  ('private.promo_custom(text,text,text,text,jsonb)',
$a$ if msg.run_id is not null then raise exception$a$,
$b$ if msg.run_id is not null and p_action='discard' and p_payload->'sent'='true' then
  -- Without 'sent' the caller thinks it is still a draft, and hears below that it already went out.
  update private.promo_messages set removed_on=coalesce(removed_on,now()) where id=msg.id;
  return jsonb_build_object('environment',p_here,'id',msg.id,'rev',msg.rev);
 end if;
 if msg.run_id is not null then raise exception$b$),
  ('public.ops_promo_messages(text,text,text,text,jsonb)',
$a$ if p_action in ('create','discard','review','send') then$a$,
$b$ if p_action='history' then
  if coalesce(p_payload->>'page','') !~ '^[1-9][0-9]{0,4}$' then
   raise exception 'Invalid request' using errcode='22023'; end if;
  return private.promo_history((p_payload->>'page')::integer)||jsonb_build_object('environment',here);
 elsif p_action in ('create','discard','review','send') then$b$),
  ('private.promo_overview(boolean)',
$a$from private.promo_messages m left join totals t on t.message_id=m.id)$a$,
$b$from private.promo_messages m left join totals t on t.message_id=m.id
     where m.removed_on is null)$b$),
  -- Removing a message from the list must not lower what was really sent.
  ('private.promo_overview(boolean)',
$a$'enabled',s.enabled,$a$,
$b$'totals',(select jsonb_build_object('sent',count(*),'delivered',count(*) filter(where delivered),
    'seen',count(*) filter(where seen)) from facts),'enabled',s.enabled,$b$)
 ) as x(fn,old,new) loop
  before:=pg_get_functiondef(e.fn::regprocedure);
  if (length(before)-length(replace(before,e.old,'')))/length(e.old)<>1 then
   raise exception 'Unexpected text in %',e.fn; end if;
  execute replace(before,e.old,e.new);
 end loop;
end $do$;
