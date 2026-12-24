-- D222. QA only: it uses the subscription simulator. Everything is rolled back.
begin;
do $$
declare
 a uuid; b uuid; k text; n integer; row_ record; sp uuid:=gen_random_uuid(); soon timestamptz:=now()+interval '2 days';
begin
 select s.owner_id into strict a from public.user_private_spaces s join public.profiles p on p.id=s.owner_id
  where not private.account_deletion_pending(s.owner_id) order by s.owner_id limit 1;
 select s.owner_id into strict b from public.user_private_spaces s join public.profiles p on p.id=s.owner_id
  where s.owner_id<>a and not private.account_deletion_pending(s.owner_id) order by s.owner_id limit 1;
 delete from public.space_members where user_id in (a,b);
 delete from public.push_devices where user_id in (a,b);
 delete from public.space_notifications where recipient_id in (a,b);
 delete from private.promo_sends where user_id in (a,b);
 delete from private.subscription_watch where user_id in (a,b);
 delete from private.subscription_simulations where user_id in (a,b);
 delete from private.announcement_consent where user_id in (a,b);
 update private.promo_settings set enabled=true where singleton;
 update private.promo_messages set active=true where family='subscription';
 update private.promo_messages set target='today' where id='sub_5_ended';
 -- Midday now, whenever the test runs.
 k:='Etc/GMT'||case when extract(hour from now() at time zone 'UTC')>=12 then '+' else '-' end
  ||abs(12-extract(hour from now() at time zone 'UTC')::int);
 update public.profiles set time_zone=k,locale='en',sleep_start_local=null,sleep_end_local=null where id in (a,b);
 insert into public.push_devices(user_id,device_id,fcm_token,platform,enabled,rich)
  values(a,gen_random_uuid(),repeat('a',40),'android',true,true),(b,gen_random_uuid(),repeat('b',40),'ios',true,true);
 assert not has_function_privilege('authenticated','private.subscription_notice_tick(uuid)','execute');
 assert not has_table_privilege('authenticated','private.subscription_watch','select');
 assert private.promo_date('2027-01-31 22:00Z','Asia/Riyadh','en')='1 February'
  and private.promo_date('2027-01-31 22:00Z','Asia/Riyadh','ar')='1 فبراير';

 -- Free period: nothing early, one notice near the end, even after "no" to news and ideas.
 insert into private.announcement_consent(user_id,enabled) values(a,false),(b,false);
 insert into private.subscription_simulations(user_id,scenario,starts_at,ends_at,trial_days,auto_renew)
  values(a,'trial',now()-interval '10 days',now()+interval '20 days',30,false);
 assert private.subscription_notice_tick(a)=0,'too early';
 update private.subscription_simulations set ends_at=soon where user_id=a;
 update private.promo_settings set enabled=false where singleton;
 assert private.subscription_notice_tick(a)=0,'master switch';
 update private.promo_settings set enabled=true where singleton;
 update public.profiles set time_zone=(select t.name from private.time_zone_names t where t.name like 'Etc/GMT%'
  and extract(hour from now() at time zone t.name) between 0 and 4 limit 1) where id=a;
 assert private.subscription_notice_tick(a)=0,'night';
 update public.profiles set time_zone=k where id=a;
 assert private.subscription_notice_tick(a)=1 and private.subscription_notice_tick(a)=0,'once';
 select * into strict row_ from public.space_notifications where recipient_id=a;
 assert row_.headline='Your free period ends on '||private.promo_date(soon,k,'en') and row_.promo->>'target'='subscription'
  and (row_.promo->>'popup_until')::timestamptz=soon,row_.headline;
 perform set_config('request.jwt.claim.role','service_role',true);
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 assert exists(select 1 from public.claim_push_outbox(50) c where c.notification_id=row_.id),'delivered after a no';

 -- It also pops up after a no, until it is read, and a new no does not cancel it.
 update private.push_outbox set state='pending',lease_until=null where notification_id=row_.id;
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 assert public.get_announcement_choice('android')->>'popup'='true','pop-up';
 perform public.set_announcement_consent(false);
 assert (select state='pending' from private.push_outbox where notification_id=row_.id),'kept in the queue';
 update public.space_notifications set read_at=now() where id=row_.id;
 assert public.get_announcement_choice('android')->>'popup'='false';

 -- It ends: one notice at once. A week later an invitation, only with consent and not in the same week.
 update private.subscription_simulations set ends_at=now()-interval '1 hour' where user_id=a;
 update private.subscription_watch set ends_at=now()-interval '1 hour' where user_id=a;
 assert private.subscription_notice_tick(a)=1;
 assert exists(select 1 from private.promo_sends where user_id=a and message_id='sub_5_ended'),'ended';
 update private.subscription_watch set ended_at=now()-interval '8 days' where user_id=a;
 update private.promo_sends set sent_at=now()-interval '8 days' where user_id=a;
 assert private.subscription_notice_tick(a)=0,'a no stops invitations';
 update private.announcement_consent set enabled=true where user_id=a;
 insert into private.promo_sends(user_id,message_id,sent_at) values(a,'idea_move',now()-interval '2 days');
 assert private.subscription_notice_tick(a)=0,'one a week';
 delete from private.promo_sends where message_id='idea_move' and user_id=a;
 insert into private.promo_sends(user_id,message_id,sent_at) values(a,'cb60_here',now()-interval '9 days');
 update public.push_devices set last_seen_at=now()-interval '70 days' where user_id=a;
 delete from auth.sessions where user_id=a; delete from private.app_installations where user_id=a;
 assert private.subscription_notice_tick(a)=0,'silence after the 60-day message';
 update public.push_devices set last_seen_at=now() where user_id=a;
 assert private.subscription_notice_tick(a)=1;
 assert exists(select 1 from private.promo_sends where user_id=a and message_id='sub_6_week_after');
 update private.promo_sends set sent_at=now()-interval '20 days' where user_id=a;
 update private.subscription_watch set ended_at=now()-interval '20 days' where user_id=a;
 assert private.subscription_notice_tick(a)=0;
 update private.subscription_watch set ended_at=now()-interval '31 days' where user_id=a;
 assert private.subscription_notice_tick(a)=1;
 assert exists(select 1 from private.promo_sends where user_id=a and message_id='sub_7_month_after');
 update private.subscription_watch set ended_at=now()-interval '90 days' where user_id=a;
 assert private.subscription_notice_tick(a)=0,'then silence';

 -- No ideas while adding is not possible.
 update auth.users set created_at='2026-01-01' where id=a;
 delete from private.promo_sends where user_id=a;
 update public.push_devices set last_seen_at=now()-interval '8 days' where user_id=a;
 assert private.promo_tick(now(),a)=0,'no idea to an ended account';

 -- A new plan makes waiting notices out of date. One that renews is not announced, a cancelled one is.
 update private.subscription_simulations set scenario='monthly',previous_plan='monthly',auto_renew=true,
  starts_at=now(),ends_at=soon,previous_end=soon where user_id=a;
 assert private.subscription_notice_tick(a)=0,'renews by itself';
 assert not exists(select 1 from public.space_notifications where recipient_id=a and read_at is null),'old notices closed';
 update private.subscription_simulations set auto_renew=false,scenario='cancel' where user_id=a;
 assert private.subscription_notice_tick(a)=1;
 assert exists(select 1 from private.promo_sends where user_id=a and message_id='sub_4_plan_soon');
 -- Renewal on again: the notice is closed, and a second cancellation is announced again.
 update private.subscription_simulations set auto_renew=true,scenario='monthly' where user_id=a;
 assert private.subscription_notice_tick(a)=0;
 assert not exists(select 1 from public.space_notifications where recipient_id=a and read_at is null),'closed again';
 update private.subscription_simulations set auto_renew=false,scenario='cancel' where user_id=a;
 assert private.subscription_notice_tick(a)=1,'cancelled again';
 -- First look during a late renewal: the paid end counts, not the old free period.
 delete from private.subscription_watch where user_id=a; delete from private.promo_sends where user_id=a;
 insert into private.subscription_receipts(store,store_reference,user_id,plan,starts_at,ends_at,auto_renew)
  values('google','test-0359',a,'monthly',now()-interval '1 month',now()-interval '1 hour',true);
 update private.subscription_simulations set scenario='expire',ends_at=now()-interval '35 days' where user_id=a;
 assert private.subscription_notice_tick(a)=0,'late renewal';
 assert (select state='active' and ended_at>now()-interval '2 hours' from private.subscription_watch where user_id=a);
 delete from private.subscription_receipts where store_reference='test-0359';
 -- A paid plan waits a day before "ended", in case the renewal is confirmed late.
 update private.subscription_simulations set scenario='expire',ends_at=now()-interval '2 hours' where user_id=a;
 update private.subscription_watch set ends_at=now()-interval '2 hours' where user_id=a;
 assert private.subscription_notice_tick(a)=0,'grace';
 update private.subscription_watch set ended_at=now()-interval '25 hours' where user_id=a;
 assert private.subscription_notice_tick(a)=1;

 -- Founder: a month before and again near the end. An iPhone that never said yes gets it too.
 insert into private.subscription_simulations(user_id,scenario,starts_at,ends_at,trial_days,auto_renew)
  values(b,'founder',now()-interval '340 days',now()+interval '25 days',30,false);
 update public.profiles set locale='ar' where id=b;
 assert private.subscription_notice_tick(b)=1;
 assert (select headline like 'تنتهي سنة المؤسسين في % %' from public.space_notifications where recipient_id=b);
 update private.subscription_simulations set ends_at=soon where user_id=b;
 assert private.subscription_notice_tick(b)=1;
 assert exists(select 1 from private.promo_sends where user_id=b and message_id='sub_3_founder_soon');

 -- A partner whose plan carries on: nothing ends, so nothing is said.
 delete from private.promo_sends where user_id=b; delete from private.subscription_watch where user_id=b;
 update private.subscription_simulations set scenario='annual',previous_plan='annual',auto_renew=true,ends_at=now()+interval '1 day' where user_id=a;
 insert into public.spaces(id,relationship_mode,created_by) values(sp,'living_together',a);
 insert into public.space_members(space_id,user_id) values(sp,a),(sp,b);
 assert private.subscription_notice_tick(b)=0,'covered by the partner';
 update private.subscription_simulations set auto_renew=false where user_id=a;
 assert private.subscription_notice_tick(b)=1,'not covered';

 -- Subscriptions off: silence, and nothing remembered.
 delete from private.subscription_simulations where user_id in (a,b);
 update private.subscription_rollout set rollout_at=null,founders_at=null where singleton;
 assert private.subscription_notice_tick(a)=0 and private.subscription_notice_tick(b)=0;
 assert not exists(select 1 from private.subscription_watch where user_id in (a,b));

 -- Only {date} may be used, and only here.
 begin update private.promo_messages set title_en='{name}' where id='sub_5_ended'; assert false; exception when check_violation then null; end;
 begin update private.promo_messages set title_en='{date}' where id='idea_move'; assert false; exception when check_violation then null; end;
end $$;
select 'subscription notice checks passed' as result;
rollback;
