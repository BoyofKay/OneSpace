-- D224. Everything is rolled back.
begin;
do $$
declare a uuid; env text; k text:=repeat('k',40); r jsonb; p jsonb; h jsonb; o jsonb; n uuid; before integer; sent_before integer;
begin
 select environment into strict env from private.mobile_ops_baseline;
 insert into private.support_ops_key(id,key_sha256) values(1,encode(extensions.digest(k,'sha256'),'hex'))
  on conflict(id) do update set key_sha256=excluded.key_sha256;
 select s.owner_id into strict a from public.user_private_spaces s join public.profiles q on q.id=s.owner_id
  where not private.account_deletion_pending(s.owner_id) order by s.owner_id limit 1;
 update public.push_devices set enabled=false where enabled;
 delete from private.announcement_consent where user_id=a;
 insert into private.announcement_consent(user_id,enabled) values(a,true);
 insert into public.push_devices(user_id,device_id,fcm_token,platform,enabled,rich)
  values(a,gen_random_uuid(),repeat('a',40),'android',true,true),(a,gen_random_uuid(),repeat('b',40),'android',true,true);
 assert not has_function_privilege('anon','private.promo_history(integer)','execute');
 before:=(public.ops_promo_messages(k,'me',env,'history','{"page":1}')->>'total')::integer;
 sent_before:=(public.ops_promo_messages(k,'me',env,'overview','{}')->'totals'->>'sent')::integer;

 r:=public.ops_promo_messages(k,'me',env,'create',jsonb_build_object('title_en','Hello','body_en','Body','cta_en','Open',
  'title_ar','مرحبا','body_ar','نص','cta_ar','افتح','art','trips','target','trips'));
 p:=r||'{"platform":"android","locale":"all","version":"all"}';
 r:=public.ops_promo_messages(k,'me',env,'review',p);
 perform public.ops_promo_messages(k,'me',env,'send',p||jsonb_build_object('proof',r->'proof','expires',r->'expires'));
 h:=public.ops_promo_messages(k,'me',env,'history','{"page":1}');
 assert (h->>'total')::integer=before+1 and h->'rows'->0->>'title'='Hello' and h->'rows'->0->>'family'='custom'
  and h->'rows'->0->>'people'='1' and h->'rows'->0->>'devices'='2' and h->'rows'->0->>'waiting'='1'
  and h->'rows'->0->>'delivered'='0' and h->'rows'->0->>'platform'='android',h::text;

 -- One phone got it: the person counts once, as delivered when nothing waits any more.
 select id into strict n from public.space_notifications where recipient_id=a and promo->>'family'='custom' and headline in ('Hello','مرحبا');
 update private.push_outbox set state='dead' where notification_id=n;
 update private.push_outbox set state='sent' where id=(select id from private.push_outbox where notification_id=n limit 1);
 update public.space_notifications set read_at=now() where id=n;

 -- Removed from the list, still in the history and in the totals. A second time changes nothing.
 -- A page that still shows a draft is told that it already went out.
 begin perform public.ops_promo_messages(k,'me',env,'discard',p||'{"sent":false}'); assert false; exception when sqlstate 'OS005' then null; end;
 perform public.ops_promo_messages(k,'me',env,'discard',p||'{"sent":true}');
 perform public.ops_promo_messages(k,'me',env,'discard',p||'{"sent":true}');
 o:=public.ops_promo_messages(k,'me',env,'overview','{}');
 assert not exists(select 1 from jsonb_array_elements(o->'messages') m where m->>'id'=p->>'id');
 assert (o->'totals'->>'sent')::integer=sent_before+1,o->>'totals';
 h:=public.ops_promo_messages(k,'me',env,'history','{"page":1}');
 assert h->'rows'->0->>'title'='Hello' and h->'rows'->0->>'waiting'='0' and h->'rows'->0->>'delivered'='1'
  and h->'rows'->0->>'seen'='1',h::text;
 begin perform public.ops_promo_messages(k,'me',env,'send',p); assert false; exception when sqlstate 'OS005' then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'discard','{"id":"cb7_todo","rev":1}'); assert false; exception when invalid_parameter_value then null; end;

 -- Automatic ones are grouped by day. Pages hold ten and do not overlap.
 insert into private.promo_sends(user_id,message_id,sent_at)
  select a,'idea_move',now()+interval '1 minute'-make_interval(days=>d) from generate_series(0,24) d;
 insert into private.promo_sends(user_id,message_id,sent_at) values(a,'idea_move',now()+interval '1 minute');
 h:=public.ops_promo_messages(k,'me',env,'history','{"page":1}');
 assert (h->>'total')::integer>=before+26 and jsonb_array_length(h->'rows')=10 and h->'rows'->0->>'people'='2',h::text;
 assert not exists(select 1 from jsonb_array_elements(h->'rows') x
  join jsonb_array_elements(public.ops_promo_messages(k,'me',env,'history','{"page":2}')->'rows') y on x->>'id'=y->>'id');
 assert public.ops_promo_messages(k,'me',env,'history','{"page":9999}')->'rows'='[]';
 foreach o in array array['{}','{"page":0}','{"page":"x"}','{"page":-1}']::jsonb[] loop
  begin perform public.ops_promo_messages(k,'me',env,'history',o); assert false; exception when invalid_parameter_value then null; end;
 end loop;
end $$;
select 'recent notification checks passed' as result;
rollback;
