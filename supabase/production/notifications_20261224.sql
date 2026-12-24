-- Customer Notifications on Production (D225, owner request 24 Dec 2026).
-- Run by .github/workflows/prod-db-upgrade.yml as one transaction. Automatic messages stay
-- switched off, and no phone receives anything from this step.
do $$
begin
 if (select environment from private.mobile_ops_baseline)<>'production' then
  raise exception 'This is not Production'; end if;
 if to_regclass('private.promo_settings') is not null then
  raise exception 'Production already has this step'; end if;
end $$;
\i supabase/schema/0354_push_signed_out_and_actions.sql
\i supabase/schema/0355_sign_out_everywhere.sql
\i supabase/schema/0356_promotional_messages.sql
\i supabase/schema/0358_manage_promotional_messages.sql
\i supabase/schema/0359_subscription_notices.sql
\i supabase/schema/0360_customized_notifications.sql
\i supabase/schema/0361_recent_notifications.sql
\i supabase/schema/0362_old_apps_stop_on_sign_out.sql

insert into supabase_migrations.schema_migrations(version,name,statements)
select to_char(now() at time zone 'utc'+x.n*interval '1 second','YYYYMMDDHH24MISS'),x.name,
 array['see supabase/schema in the repository'] from (values
 (0,'push_signed_out_and_actions_0354'),(1,'sign_out_everywhere_0355'),
 (2,'promotional_messages_0356'),(3,'manage_promotional_messages_0358'),
 (4,'subscription_notices_0359'),(5,'customized_notifications_0360'),
 (6,'recent_notifications_0361'),(7,'old_apps_stop_on_sign_out_0362')) x(n,name);

-- Nothing is kept unless the result is what runs in QA and everything is still off.
do $$
declare wrong text; mine uuid; who uuid;
begin
 select string_agg(e.name,', ') into wrong from (values
  ('private.announcement_preference','77ebab1b6f24059fb29535b1197f886c'),
  ('private.announcement_audience','09d1129bc1779e188b05c8fb43882442'),
  ('private.account_deletion_pending','7b1909e91823f802fb6f55f5d5a5f7b3'),
  ('private.push_action_set','0d8934ece4db482d7ec24021e083862e'),
  ('private.issue_push_action_token','755d9911a196a278cc48caf97328856a'),
  ('private.announcements_allowed','400cabcc63ecbb38c1f458780c470e2c'),
  ('private.promo_audience_ok','d0763987b64b2dc4d5c348d18566e1d0'),
  ('private.promo_country_ok','4cfc1cc67784fb48610a7e0ca445dc57'),
  ('private.promo_zone','bcef377bc2408bdfc0de431515d2c664'),
  ('private.promo_hours_ok','144197d207ea23fe6d091dee70a77d22'),
  ('private.promo_tick','632e88ff601a110de636f7df9cc7e6aa'),
  ('private.announcement_choice','eddcf45fd5e8ba8535647600d716ac98'),
  ('private.mobile_overview','2418549accb536856e864b9b23109341'),
  ('private.promo_text','cf1d67004868fdcec4f6c9478b0481cb'),
  ('private.promo_date','02815296cd3b4cbb87ac4b9846daf222'),
  ('private.promo_queue','a9603c9f4fdaf9d0f16825cdbeee3e08'),
  ('private.partner_covers','7f8bed452374f6dcb58e246313a22d71'),
  ('private.promo_silenced','5cd46b03dff81a9f6c7d1e4ae84267a4'),
  ('private.subscription_notice_tick','8f0dd59b0f4c24362f5fab2d10b43290'),
  ('private.promo_custom','17dccad6cd0633356baeadac595cc00e'),
  ('private.promo_next_ok','8676f1a4293754a4a44fcfd3a3d2278f'),
  ('private.promo_popup','abb0d21765da14cdbd7f105dc4b30acf'),
  ('private.promo_history','132720f8ff8c217b610486376ecdcb81'),
  ('private.promo_overview','369f2152b26178d24897def81204bccc'),
  ('public.register_push_device','4c6901997bfddb8eca6e39f7360fb2d0'),
  ('public.push_reminder_action','a708ac611e121febf9c39b308bdf270a'),
  ('public.stop_other_push_devices','25fc5eb7303c35dcb55b780b2aacc594'),
  ('public.get_announcement_choice','9a4b1a511148a4d6c2e09926f26550e7'),
  ('public.claim_push_outbox','1c17318e1f4431fbf096549ed98692aa'),
  ('public.promo_photo_ticket_open','ab766b0f8046de484d79379dd7d5b098'),
  ('public.ops_promo_messages','4862577c2b965c4ae28319a15f224005'),
  ('public.disable_push_device','c7f8cdb7a14cb3735216e1925da5bb33')
 ) e(name,hash) where e.hash is distinct from
  (select string_agg(md5(p.prosrc),',') from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname||'.'||p.proname=e.name);
 if wrong is not null then raise exception 'Different from QA: %',wrong; end if;
 if (select enabled from private.promo_settings)
  or exists(select 1 from private.announcement_consent)
  or exists(select 1 from private.announcement_audience('all','all','all'))
  or private.promo_tick()<>0 or private.subscription_notice_tick()<>0 then
  raise exception 'Messages are not fully off'; end if;
 if (select count(*) from private.promo_messages)<>50 then raise exception 'Messages missing'; end if;
 if private.promo_overview(false) is null or private.promo_history(1) is null then
  raise exception 'The page cannot be read'; end if;
 -- The live app signs out: its phone stops, as before.
 select device_id,user_id into mine,who from public.push_devices where enabled and not rich limit 1;
 if mine is not null then
  begin
   perform set_config('request.jwt.claim.sub',who::text,true);
   perform set_config('request.jwt.claims',jsonb_build_object('sub',who,'role','authenticated')::text,true);
   perform public.disable_push_device(mine);
   if exists(select 1 from public.push_devices where device_id=mine and user_id=who and enabled) then
    raise exception 'Sign-out no longer stops the phone'; end if;
   raise exception using errcode='OS999',message='undo';
  exception when sqlstate 'OS999' then null; end;
 end if;
end $$;
