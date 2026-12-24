-- Saved gift lists and the activity starter on Production (owner approved 24 Dec 2026).
-- Run by .github/workflows/prod-db-upgrade.yml as one transaction. No existing row changes.
do $$
begin
 if (select environment from private.mobile_ops_baseline)<>'production' then
  raise exception 'This is not Production'; end if;
 if to_regprocedure('public.use_occasion_proposal(uuid,uuid)') is not null then
  raise exception 'Production already has this step'; end if;
end $$;
set local lock_timeout = '5s';
\i supabase/schema/0346_qa_occasion_gift_lists.sql
\i supabase/schema/0347_qa_activity_template_key.sql

insert into supabase_migrations.schema_migrations(version,name,statements)
select to_char(now() at time zone 'utc'+x.n*interval '1 second','YYYYMMDDHH24MISS'),x.name,
 array['see supabase/schema in the repository'] from (values
 (0,'occasion_gift_lists_0346'),(1,'activity_template_key_0347')) x(n,name);

-- Nothing is kept unless the result is what runs in QA.
do $$
declare wrong text;
begin
 select string_agg(e.name,', ') into wrong from (values
  ('save_occasion_proposal','b419535705d0af806def13cc0536ed59',true),
  ('use_occasion_proposal','6d6358e5e0f3ed86bb4100ea4b2cde26',false)
 ) e(name,hash,definer) where not exists(
  select 1 from pg_proc p where p.pronamespace='public'::regnamespace and p.proname=e.name
   and md5(p.prosrc)=e.hash and p.prosecdef=e.definer
   and has_function_privilege('authenticated',p.oid,'execute')
   and not has_function_privilege('anon',p.oid,'execute'));
 if wrong is not null then raise exception 'Different from QA: %',wrong; end if;
 if not has_column_privilege('authenticated','public.activities','template_key','select,insert') then
  raise exception 'The app cannot use the activity starter'; end if;
 if not (select relrowsecurity from pg_class where oid='public.activities'::regclass) then
  raise exception 'Row security is off'; end if;
end $$;
