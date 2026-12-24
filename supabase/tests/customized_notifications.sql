-- D223. Everything is rolled back.
begin;
do $$
declare
 a uuid; b uuid; env text; k text:=repeat('k',40); r jsonb; m jsonb; id_ text; p jsonb; draft jsonb;
begin
 select environment into strict env from private.mobile_ops_baseline;
 insert into private.support_ops_key(id,key_sha256) values(1,encode(extensions.digest(k,'sha256'),'hex'))
  on conflict(id) do update set key_sha256=excluded.key_sha256;
 select s.owner_id into strict a from public.user_private_spaces s join public.profiles q on q.id=s.owner_id
  where not private.account_deletion_pending(s.owner_id) order by s.owner_id limit 1;
 select s.owner_id into strict b from public.user_private_spaces s join public.profiles q on q.id=s.owner_id
  where s.owner_id<>a and not private.account_deletion_pending(s.owner_id) order by s.owner_id limit 1;
 update public.push_devices set enabled=false where enabled;
 delete from private.announcement_consent where user_id in (a,b);
 insert into private.announcement_consent(user_id,enabled) values(a,true),(b,true);
 update private.promo_settings set enabled=false where singleton;
 update public.profiles set locale='en',time_zone='UTC',sleep_start_local=null,sleep_end_local=null where id=a;
 update public.profiles set locale='ar',time_zone='UTC',sleep_start_local=null,sleep_end_local=null where id=b;
 insert into public.push_devices(user_id,device_id,fcm_token,platform,enabled,rich)
  values(a,gen_random_uuid(),repeat('a',40),'android',true,true),(b,gen_random_uuid(),repeat('b',40),'ios',true,true);
 assert not has_function_privilege('anon','private.promo_custom(text,text,text,text,jsonb)','execute');

 draft:=jsonb_build_object('title_en','Hello','body_en','Body','cta_en','Open','title_ar','مرحبا','body_ar','نص',
  'cta_ar','افتح','art','trips','target','trips');
 r:=public.ops_promo_messages(k,'me',env,'create',draft); id_:=r->>'id';
 assert id_ like 'custom\_%' and r->>'rev'='1';
 begin perform public.ops_promo_messages(repeat('x',40),'me',env,'create',draft); assert false; exception when insufficient_privilege then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'create',draft||'{"title_en":""}'); assert false; exception when invalid_parameter_value then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'create',draft||'{"target":"bank"}'); assert false; exception when invalid_parameter_value then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'create',draft-'art'); assert false; exception when invalid_parameter_value then null; end;

 -- A saved change makes an older review worthless.
 p:=jsonb_build_object('id',id_,'rev',1,'platform','all','locale','all','version','all');
 r:=public.ops_promo_messages(k,'me',env,'review',p);
 assert r->>'accounts'='2' and r->>'devices'='2',r::text;
 perform public.ops_promo_messages(k,'me',env,'save',draft||jsonb_build_object('id',id_,'rev',1,'active',true,'title_en','Hello again'));
 begin perform public.ops_promo_messages(k,'me',env,'send',p||jsonb_build_object('proof',r->'proof','expires',r->'expires')); assert false; exception when sqlstate 'OS003' then null; end;
 p:=p||'{"rev":2}';
 begin perform public.ops_promo_messages(k,'me',env,'send',p||jsonb_build_object('proof',r->'proof','expires',r->'expires')); assert false; exception when sqlstate 'OS004' then null; end;
 r:=public.ops_promo_messages(k,'me',env,'review',p);
 begin perform public.ops_promo_messages(k,'other',env,'send',p||jsonb_build_object('proof',r->'proof','expires',r->'expires')); assert false; exception when sqlstate 'OS004' then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'send',p||'{"locale":"ar"}'||jsonb_build_object('proof',r->'proof','expires',r->'expires')); assert false; exception when sqlstate 'OS004' then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'send',p); assert false; exception when sqlstate 'OS004' then null; end;

 r:=public.ops_promo_messages(k,'me',env,'send',p||jsonb_build_object('proof',r->'proof','expires',r->'expires'));
 assert r->>'queued'='2' and r->>'accounts'='2';
 assert (select headline='Hello again' and promo->>'cta'='Open' and promo->>'target'='trips' from public.space_notifications
  where recipient_id=a and promo->>'family'='custom');
 assert (select headline='مرحبا' and promo->>'cta'='افتح' from public.space_notifications
  where recipient_id=b and promo->>'family'='custom');
 begin perform public.ops_promo_messages(k,'me',env,'send',p); assert false; exception when sqlstate 'OS005' then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'save',draft||jsonb_build_object('id',id_,'rev',2,'active',true)); assert false; exception when sqlstate 'OS005' then null; end;
 begin perform public.ops_promo_messages(k,'me',env,'discard',p); assert false; exception when sqlstate 'OS005' then null; end;

 m:=public.ops_promo_messages(k,'me',env,'overview','{}');
 assert exists(select 1 from jsonb_array_elements(m->'messages') x where x->>'id'=id_ and x->>'sent'='2'
  and x->>'sent_on' is not null and x->>'family'='custom');
 assert jsonb_typeof(m->'versions')='array';
 assert (select h->>'accounts'='2' and h->>'devices'='2' from jsonb_array_elements(private.mobile_overview()->'history') h
  where h->>'title'='Hello again');

 assert (select private.promo_hours_ok(recipient_id,push_due_at) and push_due_at<now()+interval '15 hours'
  from public.space_notifications where recipient_id=a and promo->>'family'='custom'),'hours';
 assert private.promo_next_ok(a,'2027-03-01 02:10Z')='2027-03-01 10:00Z' and private.promo_next_ok(a,'2027-03-01 21:40Z')='2027-03-02 10:00Z'
  and private.promo_next_ok(a,'2027-03-01 12:07Z')='2027-03-01 12:07Z';

 -- Delivered and shown as a pop-up although automatic messages are paused, but not after a no.
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 assert public.get_announcement_choice('android')->>'popup'='true';
 -- A newer automatic message stays quiet while those are paused.
 insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,object_id,headline,
  push_title,push_body,push_due_at,created_at,promo)
 values(a,a,a,'announcement','announcement',gen_random_uuid(),'Auto','Auto','Auto',now(),now()+interval '1 second',
  jsonb_build_object('art','trips','target','trips','cta','x','popup_until',now()+interval '1 day'));
 assert (select headline='Hello again' from public.space_notifications
  where id=(public.get_announcement_choice('android')->>'popup_id')::uuid),'popup id';
 perform public.set_announcement_consent(false);
 assert public.get_announcement_choice('android')->>'popup'='false';
 perform set_config('request.jwt.claim.role','service_role',true);
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 update private.push_outbox o set next_attempt_at=now() from public.space_notifications n
  where n.id=o.notification_id and n.promo->>'family'='custom';
 assert (select count(*) from public.claim_push_outbox(50) c where c.title in ('Hello again','مرحبا'))=1;

 -- Twelve hours after its moment it is dropped, not sent weeks later.
 update private.push_outbox o set state='pending',lease_until=null from public.space_notifications n
  where n.id=o.notification_id and n.promo->>'family'='custom';
 update public.space_notifications set push_due_at=now()-interval '13 hours' where promo->>'family'='custom';
 perform public.claim_push_outbox(50);
 assert not exists(select 1 from private.push_outbox o join public.space_notifications n on n.id=o.notification_id
  where n.promo->>'family'='custom' and o.state<>'dead');

 -- A draft can be thrown away, an automatic message cannot.
 r:=public.ops_promo_messages(k,'me',env,'create',draft);
 perform public.ops_promo_messages(k,'me',env,'discard',r);
 assert not exists(select 1 from private.promo_messages where id=r->>'id');
 begin perform public.ops_promo_messages(k,'me',env,'discard','{"id":"cb7_todo","rev":1}'); assert false; exception when invalid_parameter_value then null; end;
end $$;
select 'customized notification checks passed' as result;
rollback;
