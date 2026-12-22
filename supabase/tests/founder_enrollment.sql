-- QA only. Local fixtures exercise the real signup triggers and website confirmation
-- without calling Auth, mail delivery or any other external service.
begin;
set local plpgsql.check_asserts = on;
set local time zone 'UTC';
do $$
declare
 dummy_key text:=gen_random_uuid()::text;
 web_id uuid:=gen_random_uuid(); web_mail text:=web_id::text||'@example.invalid';
 reserved_id uuid:=gen_random_uuid(); ordinary_id uuid;
 token text; invite text; partner_mail text; phase text;
 result jsonb; baseline jsonb; receipt jsonb; subscription jsonb;
 used_before integer; retired_before integer; rev integer; bad_limit integer; started timestamptz;
begin
 if (select environment from private.mobile_ops_baseline) is distinct from 'qa' then
   raise exception 'Founder enrollment tests require QA';
 end if;
 assert not has_table_privilege('authenticated','private.founder_enrollment','select,update');
 assert not has_table_privilege('anon','private.founder_enrollment','select,update');
 assert not has_function_privilege('authenticated','public.ops_founder_enrollment(text,text,text,text,integer,integer)','execute');
 begin
   perform public.ops_founder_enrollment(dummy_key,'test','qa','status',null,null);
   raise exception 'Unverified administrator accepted';
 exception when insufficient_privilege then null; end;
 update private.support_ops_key set key_sha256=encode(extensions.digest(dummy_key,'sha256'),'hex') where id=1;
 assert found,'missing QA operations key';
 begin
   perform public.ops_founder_enrollment(dummy_key,'test','production','status',null,null);
   raise exception 'QA accepted a Production request';
 exception when insufficient_privilege then null; end;

 -- Reset the window inside this transaction so the test can be rerun after launch.
 update private.founder_enrollment set member_limit=500,started_at=null,ends_at=null where singleton;
 select retired into strict retired_before from private.founder_enrollment where singleton;
 set local role anon;
 baseline:=public.ops_founder_enrollment(dummy_key,'test','qa','status',null,null);
 reset role;
 assert baseline @> '{"environment":"qa","status":"open","limit":500,"started_at":null,"ends_at":null}';
 used_before:=(baseline->>'used')::int;
 assert used_before=(baseline->>'confirmed')::int+(baseline->>'pending')::int;
 assert (baseline->>'remaining')::int=500-used_before and used_before<=497,'QA needs three free test places';
 assert (baseline->>'server_time')::timestamptz is not null;
 rev:=(baseline->>'revision')::int;
 foreach bad_limit in array array[0,501] loop
   begin
     perform public.ops_founder_enrollment(dummy_key,'test','qa','limit',bad_limit,rev);
     raise exception 'Out-of-range limit accepted';
   exception when invalid_parameter_value then null; end;
 end loop;

 -- An existing confirmed website Founder and one unconfirmed app offer fill the cap.
 result:=public.ops_founder_enrollment(dummy_key,'test','qa','limit',used_before+2,rev);
 assert (result->>'revision')::int=rev+1 and (result->>'remaining')::int=2;
 begin
   perform public.ops_founder_enrollment(dummy_key,'test','qa','start',null,rev);
   raise exception 'Stale revision allowed a launch';
 exception when serialization_failure then null; end;
 token:=encode(extensions.gen_random_bytes(24),'hex');
 insert into private.founder_members(email,email_norm,consent_launch,consent_at,token_hash,token_expires_at)
 values(web_mail,web_mail,true,now(),encode(extensions.digest(token,'sha256'),'hex'),now()+interval '1 day');
 receipt:=public.founder_confirm(token);
 assert receipt @> '{"status":"confirmed","couple_status":"founder"}' and private.is_website_founder(web_mail);
 invite:=receipt->>'invite_code';
 assert length(invite)>0;
 assert public.founder_confirm(token) @> '{"status":"already","couple_status":"founder"}','replaying a token cannot allocate twice';
 insert into auth.users(id,aud,role,email,created_at)
 values(reserved_id,'authenticated','authenticated',reserved_id::text||'@example.invalid',now());
 assert (select raw_app_meta_data @> '{"onespace_founder_offer":true}' and raw_user_meta_data @> '{"founder":true}'
   from auth.users where id=reserved_id),'app signup must reserve the last place';
 result:=public.ops_founder_enrollment(dummy_key,'test','qa','status',null,null);
 assert result @> '{"status":"full","remaining":0}' and (result->>'used')::int=used_before+2;
 assert (result->>'pending')::int=(baseline->>'pending')::int+1;
 assert (result->>'confirmed')::int=(baseline->>'confirmed')::int+1;
 rev:=(result->>'revision')::int;
 begin
   perform public.ops_founder_enrollment(dummy_key,'test','qa','limit',used_before+1,rev);
   raise exception 'Limit below occupied and reserved places accepted';
 exception when invalid_parameter_value then null; end;
 begin
   perform public.ops_founder_enrollment(dummy_key,'test','qa','start',null,rev);
   raise exception 'Launch accepted when full';
 exception when serialization_failure then null; end;

 foreach phase in array array['full','ended'] loop
   if phase='ended' then
     -- Leave one place available to isolate the deadline from the count.
     result:=public.ops_founder_enrollment(dummy_key,'test','qa','limit',used_before+3,rev);
     result:=public.ops_founder_enrollment(dummy_key,'test','qa','start',null,(result->>'revision')::int);
     started:=(result->>'started_at')::timestamptz;
     assert result @> '{"status":"open","remaining":1}' and started between now() and clock_timestamp();
     assert (result->>'ends_at')::timestamptz =
       (((started at time zone 'Asia/Riyadh')+interval '1 month') at time zone 'Asia/Riyadh'),'one Riyadh calendar month';
     begin
       perform public.ops_founder_enrollment(dummy_key,'test','qa','start',null,(result->>'revision')::int);
       raise exception 'Restart allowed';
     exception when serialization_failure then null; end;
     update private.founder_enrollment set started_at=date_trunc('month',now())-interval '2 months',
       ends_at=date_trunc('month',now())-interval '1 month' where singleton;
   end if;
   ordinary_id:=gen_random_uuid();
   insert into auth.users(id,aud,role,email,created_at,email_confirmed_at,raw_user_meta_data,raw_app_meta_data)
   values(ordinary_id,'authenticated','authenticated',ordinary_id::text||'@example.invalid',now(),now(),
     '{"founder":true,"language":"ar"}','{"onespace_founder_offer":true,"provider":"email"}');
   assert (select not (raw_app_meta_data ? 'onespace_founder_offer') and not (raw_user_meta_data ? 'founder')
     and raw_user_meta_data->>'language'='ar' and raw_app_meta_data->>'provider'='email' from auth.users where id=ordinary_id),
     'ordinary registration should succeed with Founder claims removed';
   assert not exists(select from private.app_founders where user_id=ordinary_id);
   partner_mail:=gen_random_uuid()::text||'@example.invalid';
   token:=encode(extensions.gen_random_bytes(24),'hex');
   insert into private.founder_members(email,email_norm,consent_launch,consent_at,invite_code_used,token_hash,token_expires_at)
   values(partner_mail,partner_mail,true,now(),invite,encode(extensions.digest(token,'sha256'),'hex'),now()+interval '1 day');
   receipt:=public.founder_confirm(token);
   assert receipt @> '{"status":"confirmed","couple_status":"waitlist"}' and not private.is_website_founder(partner_mail),
     'partner invitations must respect both closing conditions';
   assert private.is_website_founder(web_mail),'the inviting Founder keeps their place';
   result:=public.ops_founder_enrollment(dummy_key,'test','qa','status',null,null);
   assert result->>'status'=phase and (result->>'used')::int=used_before+2 and (result->>'remaining')::int=0;
 end loop;

 -- Existing promises survive closure. Neither confirmation consumes another place.
 update auth.users set email_confirmed_at=now() where id=reserved_id;
 insert into auth.users(id,aud,role,email,created_at,email_confirmed_at)
 values(web_id,'authenticated','authenticated',web_mail,now(),now());
 assert exists(select from private.app_founders where user_id=reserved_id and source='app');
 assert exists(select from private.app_founders where user_id=web_id and source='website');
 result:=public.ops_founder_enrollment(dummy_key,'test','qa','status',null,null);
 assert result->>'status'='ended' and (result->>'used')::int=used_before+2;
 assert (result->>'confirmed')::int=(baseline->>'confirmed')::int+2 and result->'pending'=baseline->'pending';
 if exists(select from private.subscription_rollout where rollout_at<=now()) then
   subscription:=private.own_subscription(reserved_id);
   assert subscription->>'state'='founder' and (subscription->>'ends_at')::timestamptz=now()+interval '1 year';
   assert private.own_subscription(web_id)->>'state'='founder';
   assert private.own_subscription(ordinary_id)->>'state'='trial';
 end if;
 assert (select count(*)=3 from private.founder_enrollment_changes
   where revision>(baseline->>'revision')::int),'only successful edits create a history entry';

 -- Simulate removal of just the synthetic awards. The app-only place remains
 -- consumed, and the website award is already counted by its confirmed email.
 delete from private.app_founders where user_id in (reserved_id,web_id);
 assert (select retired=retired_before+1 from private.founder_enrollment where singleton);
 result:=public.ops_founder_enrollment(dummy_key,'test','qa','status',null,null);
 assert (result->>'used')::int=used_before+2 and private.is_website_founder(web_mail);
end$$;
select 'Founder enrollment checks passed' as result;
rollback;
