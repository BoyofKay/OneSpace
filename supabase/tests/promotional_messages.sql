-- D219. QA or a scratch database only. Everything is rolled back; no push worker is called.
begin;
do $$
declare
 a uuid; b uuid; dev uuid:=gen_random_uuid(); base timestamptz; t timestamptz; n integer; k text; j jsonb;
 seen text[]:='{}'; row_ record; i integer; notice uuid;
begin
 -- Two accounts without a partner, reset to a known state inside this transaction.
 select s.owner_id into strict a from public.user_private_spaces s join public.profiles p on p.id=s.owner_id
  where not private.account_deletion_pending(s.owner_id) order by s.owner_id limit 1;
 select s.owner_id into strict b from public.user_private_spaces s join public.profiles p on p.id=s.owner_id
  where s.owner_id<>a and not private.account_deletion_pending(s.owner_id) order by s.owner_id limit 1;
 delete from public.space_members where user_id in (a,b);
 delete from public.push_devices where user_id in (a,b);
 delete from private.app_installations where user_id in (a,b);
 delete from private.announcement_consent where user_id in (a,b);
 delete from public.account_holiday_countries where user_id in (a,b);
 delete from public.space_notifications where recipient_id in (a,b);
 delete from private.promo_sends where user_id in (a,b);
 delete from auth.sessions where user_id in (a,b);
 update auth.users set created_at='2026-01-01' where id in (a,b);
 update public.profiles set time_zone='Asia/Riyadh',locale='ar',sleep_start_local=null,sleep_end_local=null where id=a;
 update public.profiles set time_zone='America/Toronto',locale='en',sleep_start_local=null,sleep_end_local=null where id=b;

 -- Access.
 assert not has_function_privilege('authenticated','private.promo_tick(timestamptz,uuid)','execute');
 assert not has_function_privilege('anon','public.get_announcement_choice(text)','execute');
 assert not has_table_privilege('authenticated','private.promo_sends','select');

 -- 5 April 2027, 12:00 in Riyadh. No holiday is near.
 base:='2027-04-05 12:00+03';
 insert into public.push_devices(user_id,device_id,fcm_token,platform,enabled,rich,last_seen_at)
  values(a,dev,repeat('a',40),'android',true,true,base-interval '6 days');
 update private.promo_settings set enabled=false;
 assert private.promo_tick(base+interval '30 days',a)=0,'off switch';
 assert not private.announcements_allowed(a,'android'),'no default before launch';
 update private.promo_settings set enabled=true;

 -- Android starts on, iPhone starts off.
 assert private.announcements_allowed(a,'android') and not private.announcements_allowed(a,'ios');

 -- Outside 10:00-20:00 local.
 assert private.promo_tick('2027-04-13 09:30+03',a)=0,'too early';
 assert private.promo_tick('2027-04-13 20:05+03',a)=0,'too late';
 update public.profiles set sleep_start_local='09:00',sleep_end_local='15:00' where id=a;
 assert private.promo_tick('2027-04-13 12:00+03',a)=0,'asleep';
 update public.profiles set sleep_start_local=null,sleep_end_local=null where id=a;

 -- Idle people get days 7, 14, 30 and 60 since opening, then nothing.
 update public.push_devices set last_seen_at=base where user_id=a;
 insert into private.promo_sends(user_id,message_id,sent_at) values(a,'idea_move',base-interval '7 days');
 for i in 1..120 loop
  t:=base+make_interval(days=>i);
  if private.promo_tick(t,a)=1 then
   select m.stage::text into k from private.promo_sends x join private.promo_messages m on m.id=x.message_id
    where x.user_id=a order by x.sent_at desc limit 1;
   seen:=seen||(coalesce(k,'other')||'@'||i);
  end if;
  assert private.promo_tick(t+interval '1 hour',a)=0,'once a day';
 end loop;
 -- 3 June (day 59) is the summer message, so the last one waits a week.
 assert seen=array['7@7','14@14','30@30','other@59','60@66'],'stages '||seen::text;
 assert private.promo_tick('2027-08-27 12:00+03',a)=0,'no holiday after the last message';
 assert (select bool_and(headline ~ '[ء-ي]') from public.space_notifications where recipient_id=a),'Arabic';
 assert (select bool_and(promo ? 'target' and promo ? 'art' and promo ? 'cta' and promo ? 'popup_until')
  from public.space_notifications where recipient_id=a);

 -- Active people get an idea every two weeks, with no repeat until all that fit were used.
 insert into public.push_devices(user_id,device_id,fcm_token,platform,enabled,rich,last_seen_at)
  values(b,gen_random_uuid(),repeat('b',40),'android',true,true,base);
 for i in 0..125 loop
  t:='2027-06-14 12:00-04'::timestamptz+make_interval(days=>i);
  update public.push_devices set last_seen_at=t-interval '1 hour' where user_id=b;
  perform private.promo_tick(t,b);
 end loop;
 select count(*),count(distinct message_id) into n,i from private.promo_sends x
  join private.promo_messages m on m.id=x.message_id where x.user_id=b and m.family='idea';
 assert n between 8 and 9 and n=i,'ideas '||n||'/'||i;
 assert not exists(select 1 from private.promo_sends where user_id=b and message_id='idea_film'),'couples only';
 assert not exists(select 1 from private.promo_sends x join private.promo_sends y on y.user_id=x.user_id
  and y.id<>x.id and y.sent_at>=x.sent_at and y.sent_at<x.sent_at+interval '7 days' where x.user_id=b),'weekly limit';

 -- Holidays follow the person's holiday countries.
 delete from private.promo_sends where user_id in (a,b);
 delete from public.space_notifications where recipient_id in (a,b);
 insert into public.account_holiday_countries(user_id,country_code) values(a,'SA'),(b,'US');
 update public.push_devices set last_seen_at='2027-11-18 08:00-05' where user_id in (a,b);
 assert private.promo_tick('2027-11-18 12:00-05',b)=1;
 assert exists(select 1 from private.promo_sends where user_id=b and message_id='hol_thanksgiving'),'25 Nov 2027';
 perform private.promo_tick('2027-11-18 12:00+03',a);
 assert not exists(select 1 from private.promo_sends x join private.promo_messages m on m.id=x.message_id
  where x.user_id=a and m.family='holiday'),'not in Riyadh';
 delete from private.promo_sends where user_id=a;
 update public.push_devices set last_seen_at='2027-12-28 08:00+03' where user_id=a;
 assert private.promo_tick('2027-12-28 12:00+03',a)=0,'the holiday this week wins';
 assert private.promo_tick('2028-01-01 12:00+03',a)=1;
 assert exists(select 1 from private.promo_sends where user_id=a and message_id='hol_new_year');
 assert (select (promo->>'popup_until')::timestamptz='2028-01-02 00:00+03' from public.space_notifications
  where recipient_id=a order by created_at desc limit 1),'holiday pop-up ends with the day';

 -- Summer comes in December for Sydney.
 delete from private.promo_sends where user_id=b;
 update public.account_holiday_countries set country_code='AU' where user_id=b;
 update public.push_devices set last_seen_at='2028-06-02 08:00-04' where user_id=b;
 perform private.promo_tick('2028-06-03 12:00-04',b);
 assert not exists(select 1 from private.promo_sends where user_id=b and message_id='hol_summer'),'June is winter';
 delete from private.promo_sends where user_id=b;
 update public.push_devices set last_seen_at='2028-12-02 08:00-05' where user_id=b;
 perform private.promo_tick('2028-12-03 12:00-05',b);
 assert exists(select 1 from private.promo_sends where user_id=b and message_id='hol_summer'),'December is summer';

 -- A person who uses the app with notifications blocked is not treated as gone.
 delete from private.promo_sends where user_id=b;
 insert into auth.sessions(id,user_id,created_at,updated_at,refreshed_at)
  values(gen_random_uuid(),b,'2029-01-01','2029-04-12','2029-04-12 09:00');
 perform private.promo_tick('2029-04-13 12:00-04',b);
 assert (select m.family='idea' from private.promo_sends x join private.promo_messages m on m.id=x.message_id
  where x.user_id=b),'a recent session counts as use';

 -- Unknown time zone: server time.
 delete from private.promo_sends where user_id=a;
 update public.profiles set time_zone=null where id=a;
 update public.push_devices set last_seen_at='2027-04-12 08:00Z' where user_id=a;
 assert private.promo_tick('2027-04-13 09:30Z',a)=0 and private.promo_tick('2027-04-13 10:30Z',a)=1,'server time';

 -- Delivery: button label and picture reach the worker, once.
 delete from public.space_notifications where recipient_id in (a,b);
 delete from private.promo_sends where user_id=a;
 update public.push_devices set last_seen_at=now() where user_id=a;
 insert into private.promo_sends(user_id,message_id,sent_at) values(a,'idea_move',now());
 insert into public.space_notifications(private_space_id,recipient_id,actor_id,kind,object_kind,object_id,
  headline,detail,push_title,push_body,promo) values(a,a,a,'announcement','announcement',gen_random_uuid(),
  'T','B','T','B','{"art":"trips","target":"trips","cta":"Go"}') returning id into notice;
 insert into private.push_outbox(notification_id,device_record_id,event_at,next_attempt_at)
  select notice,id,now(),now() from public.push_devices where user_id=a;
 -- A zone where it is about midday now, then one where it is about midnight.
 k:='Etc/GMT'||case when extract(hour from now() at time zone 'UTC')>=12 then '+' else '-' end
  ||abs(12-extract(hour from now() at time zone 'UTC')::int);
 update public.profiles set time_zone=k where id=a;
 perform set_config('request.jwt.claim.role','service_role',true);
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 select * into row_ from public.claim_push_outbox(50) c where c.notification_id=notice;
 assert row_.action_set='open' and row_.cta='Go' and row_.art='trips','claim';
 -- A push that was delayed into the night is dropped.
 update private.push_outbox set state='pending',lease_until=null where notification_id=notice;
 update public.profiles set time_zone=(select t.name from private.time_zone_names t where t.name like 'Etc/GMT%'
  and extract(hour from now() at time zone t.name) between 0 and 4 limit 1) where id=a;
 assert not exists(select 1 from public.claim_push_outbox(50) c where c.notification_id=notice),'night';
 update public.profiles set time_zone=k where id=a;
 -- Switching everything off stops what is still queued.
 update private.push_outbox set state='pending',lease_until=null where notification_id=notice;
 update private.promo_settings set enabled=false;
 assert not exists(select 1 from public.claim_push_outbox(50) c where c.notification_id=notice),'kill switch';
 assert (select state='dead' from private.push_outbox where notification_id=notice);
 update private.promo_settings set enabled=true;

 -- The question and the switch, as the person.
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 set local role authenticated;
 assert public.get_announcement_choice('android')-'popup_id'='{"ask":true,"popup":true,"enabled":true}';
 assert public.get_announcement_choice('ios')-'popup_id'='{"ask":true,"popup":false,"enabled":false}';
 assert public.set_announcement_consent(false) is false;
 assert public.get_announcement_choice('android')-'popup_id'='{"ask":false,"popup":false,"enabled":false}';
 reset role;
 delete from private.promo_sends where user_id=a;
 assert private.promo_tick('2027-04-13 12:00+00',a)=0,'No is respected';
 assert public.set_announcement_consent(true);
 assert private.announcements_allowed(a,'ios');
end $$;
select 'promotional message checks passed' as result;
rollback;
