-- D221. QA or a scratch database only. Everything is rolled back; no push worker is called.
begin;
do $$
declare
 a uuid; dev uuid; dev2 uuid; k text:=repeat('k',40); j jsonb; m jsonb; notice uuid; n integer; photo text;
 row_ record; code text; bad jsonb; good jsonb; mail text;
 function_ text:='public.ops_promo_messages(text,text,text,text,jsonb)';
begin
 update private.support_ops_key set key_sha256=encode(extensions.digest(k,'sha256'),'hex') where id=1;
 select s.owner_id into strict a from public.user_private_spaces s join auth.users u on u.id=s.owner_id
  where not private.account_deletion_pending(s.owner_id) and u.email is not null order by s.owner_id limit 1;
 select email into mail from auth.users where id=a;
 delete from public.push_devices where user_id=a;
 delete from public.space_notifications where recipient_id=a;
 delete from private.promo_sends where user_id=a;
 update private.promo_settings set enabled=false,test_user=null;

 -- Access.
 assert has_function_privilege('anon',function_,'execute') and not has_function_privilege('authenticated',function_,'execute');
 assert not has_function_privilege('anon','private.promo_overview(boolean)','execute');
 assert not has_table_privilege('anon','private.promo_photo_tickets','select');
 foreach code in array array['wrong','env'] loop
  begin
   perform public.ops_promo_messages(case when code='wrong' then repeat('x',40) else k end,'me',
    case when code='env' then 'production' else 'qa' end,'overview','{}');
   assert false,'must refuse '||code;
  exception when insufficient_privilege then null; end;
 end loop;

 j:=public.ops_promo_messages(k,'me','qa','overview','{}');
 assert jsonb_array_length(j->'messages')=(select count(*) from private.promo_messages) and j->>'enabled'='false';
 assert (select jsonb_array_length(x->'dates')>8 from jsonb_array_elements(j->'messages') x where x->>'id'='hol_new_year');

 -- Saving words, picture, link and dates.
 select x into m from jsonb_array_elements(j->'messages') x where x->>'id'='hol_new_year';
 good:=m||jsonb_build_object('title_en',' Hello 2027 ','target','trips','art','photo:spring','active',true,
  'dates',jsonb_build_array(jsonb_build_object('on_date',current_date+5,'countries',array['US','CA'],'not_countries',null),
   jsonb_build_object('on_date',current_date+400,'countries',null,'not_countries',null)));
 insert into private.promo_calendar(message_id,on_date) values('hol_new_year',current_date-3);
 assert (public.ops_promo_messages(k,'me','qa','save',good)->>'rev')::int=(m->>'rev')::int+1;
 assert (select title_en='Hello 2027' and target='trips' and art='photo:spring' and updated_by='me'
  from private.promo_messages where id='hol_new_year');
 assert (select array_agg(on_date-current_date order by on_date)=array[-3,5,400] from private.promo_calendar
  where message_id='hol_new_year' and on_date>current_date-9),'coming dates replaced, past kept';
 begin
  perform public.ops_promo_messages(k,'me','qa','save',good); assert false,'stale copy';
 exception when sqlstate 'OS003' then null; end;
 good:=good||jsonb_build_object('rev',(m->>'rev')::int+1);
 foreach bad in array array['{"title_en":""}','{"title_ar":"a\nb"}','{"target":"settings"}','{"art":"https://x.y/z.jpg"}',
  '{"art":"upload:11111111-1111-1111-1111-111111111111"}','{"active":"yes"}','{"dates":[{"on_date":"2020-01-01"}]}',
  '{"dates":[{"on_date":"2027-02-31"}]}','{"dates":[{"on_date":null}]}','{"dates":{}}','{"id":"nope"}']::jsonb[]
  ||jsonb_build_object('body_en',repeat('x',201))
  ||jsonb_build_object('dates',jsonb_build_array(jsonb_build_object('on_date',current_date+9),jsonb_build_object('on_date',current_date+9)))
  ||jsonb_build_object('dates',jsonb_build_array(jsonb_build_object('on_date',current_date+9,'countries',array['usa']))) loop
  begin
   perform public.ops_promo_messages(k,'me','qa','save',good||bad); assert false,'must refuse '||bad::text;
  exception when invalid_parameter_value then null; end;
 end loop;
 begin -- Only holidays have dates.
  perform public.ops_promo_messages(k,'me','qa','save',(select x from jsonb_array_elements(j->'messages') x where x->>'id'='idea_move'));
  assert false,'dates on an idea';
 exception when invalid_parameter_value then null; end;
 assert (select count(*)=3 from private.promo_calendar where message_id='hol_new_year' and on_date>current_date-9),'a refused save changes nothing';

 -- A photo needs a name issued a moment ago.
 photo:=public.ops_promo_messages(k,'me','qa','photo','{}')->>'name';
 assert public.promo_photo_ticket_open(photo||'.jpg') and not public.promo_photo_ticket_open('../'||photo||'.jpg');
 set local role anon;
 insert into storage.objects(bucket_id,name) values('onespace-promo',photo||'.jpg');
 begin
  insert into storage.objects(bucket_id,name) values('onespace-promo',gen_random_uuid()||'.jpg'); assert false,'no ticket';
 exception when insufficient_privilege then null; end;
 reset role;
 perform public.ops_promo_messages(k,'me','qa','save',(good-'dates')||jsonb_build_object('art','upload:'||photo));
 assert (select count(*)=3 from private.promo_calendar where message_id='hol_new_year' and on_date>current_date-9),'absent dates stay';
 update private.promo_photo_tickets set expires_at=now()-interval '1 second';
 assert not public.promo_photo_ticket_open(photo||'.jpg'),'expired';

 -- A test: one QA account, switched off, at any hour, after "no", outside the weekly limit.
 begin
  perform public.ops_promo_messages(k,'me','qa','test','{"id":"cb7_todo","locale":"en","email":"nobody@example.invalid"}');
  assert false,'unknown account';
 exception when sqlstate 'OS001' then null; end;
 begin
  perform public.ops_promo_messages(k,'me','qa','test',jsonb_build_object('id','cb7_todo','locale','en','email',mail));
  assert false,'no phone';
 exception when sqlstate 'OS002' then null; end;
 insert into public.push_devices(user_id,device_id,fcm_token,platform,enabled,rich)
  values(a,gen_random_uuid(),repeat('a',40),'android',true,true) returning id into dev;
 insert into private.announcement_consent(user_id,enabled) values(a,false)
  on conflict(user_id) do update set enabled=false;
 update public.profiles set time_zone=(select t.name from private.time_zone_names t where t.name like 'Etc/GMT%'
  and extract(hour from now() at time zone t.name) between 0 and 4 limit 1) where id=a;
 j:=public.ops_promo_messages(k,'me','qa','test',jsonb_build_object('id','hol_new_year','locale','ar','email',' '||upper(mail)));
 assert j->>'phones'='1';
 select id into strict notice from public.space_notifications where recipient_id=a and promo->>'test'='true'
  and headline=(select title_ar from private.promo_messages where id='hol_new_year')
  and (promo->>'popup_until')::timestamptz>now()+interval '13 days';
 assert not exists(select 1 from private.promo_sends where user_id=a),'a test is not counted';
 -- An ordinary message in the same situation is dropped.
 insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,object_id,
  headline,detail,push_title,push_body,promo) values(a,a,a,'announcement','announcement',gen_random_uuid(),
  'T','B','T','B','{"art":"trips","target":"trips","cta":"Go"}');
 insert into private.push_outbox(notification_id,device_record_id,event_at,next_attempt_at)
  select id,dev,now(),now() from public.space_notifications where recipient_id=a and headline='T';
 perform set_config('request.jwt.claim.role','service_role',true);
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 select count(*),min(c.art) into n,code from public.claim_push_outbox(50) c
  join public.space_notifications s on s.id=c.notification_id where s.recipient_id=a;
 assert n=1 and code='upload:'||photo,'only the test goes out';
 update private.push_outbox set state='sent',sent_at=now() where notification_id=notice;
 j:=public.ops_promo_messages(k,'me','qa','overview','{}');
 assert j->>'test_email'=mail and j#>>'{tests,0,delivered}'='true' and j#>>'{tests,0,seen}'='false';

 -- The test also pops up in the app, until it is read.
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 assert public.get_announcement_choice('android')->>'popup'='true','test pop-up';
 update public.space_notifications set read_at=now() where id=notice;
 assert public.get_announcement_choice('android')->>'popup'='false';

 -- The switch, then a real message is counted with its delivery and reading.
 delete from public.space_notifications where recipient_id=a;
 assert public.ops_promo_messages(k,'me','qa','switch','{"enabled":true}')->>'enabled'='true';
 delete from private.announcement_consent where user_id=a;
 update auth.users set created_at='2026-01-01' where id=a;
 update public.profiles set time_zone='UTC',sleep_start_local=null,sleep_end_local=null where id=a;
 delete from auth.sessions where user_id=a; delete from private.app_installations where user_id=a;
 update public.push_devices set last_seen_at=now()-interval '8 days' where user_id=a;
 delete from private.promo_calendar where on_date between current_date-1 and current_date+8;
 assert private.promo_tick(date_trunc('day',now() at time zone 'UTC') at time zone 'UTC'+interval '12 hours',a)=1;
 select notification_id into strict notice from private.promo_sends where user_id=a;
 update private.push_outbox set state='sent' where notification_id=notice;
 update public.space_notifications set read_at=now() where id=notice;
 j:=public.ops_promo_messages(k,'me','qa','overview','{}');
 assert exists(select 1 from jsonb_array_elements(j->'messages') x join private.promo_sends s on s.message_id=x->>'id'
  where s.user_id=a and (x->>'sent')::int>=1 and (x->>'delivered')::int>=1 and (x->>'seen')::int>=1);
 assert jsonb_array_length(j->'days')>=1 and (j->>'reachable')::int>=1;
 assert j::text not like '%'||a::text||'%','no account leaves';

 -- Tests never exist outside QA.
 update private.mobile_ops_baseline set environment='production';
 begin
  perform public.ops_promo_messages(k,'me','production','test',jsonb_build_object('id','cb7_todo','locale','en','email',mail));
  assert false,'production test';
 exception when insufficient_privilege then null; end;
 assert (public.ops_promo_messages(k,'me','production','overview','{}')->'test_email')='null';
end $$;
select 'message management checks passed' as result;
rollback;
