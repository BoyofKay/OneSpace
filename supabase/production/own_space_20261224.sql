-- Private space for everyone (D230) on Production (owner approved 24 Dec 2026).
-- Run by .github/workflows/prod-db-upgrade.yml as one transaction. No existing row changes.
-- The run log can be public: this file never prints a name, an id or any content.
do $$
begin
 if (select environment from private.mobile_ops_baseline)<>'production' then
  raise exception 'This is not Production'; end if;
 if to_regprocedure('public.onespace_my_today(date)') is not null then
  raise exception 'Production already has this step'; end if;
end $$;
set local lock_timeout = '5s';

-- 0363 was written against these exact functions.
do $$
declare wrong text;
begin
 select string_agg(e.name,', ') into wrong from (values
  ('private.accept_invitation(text)','c04b2438'),
  ('private.create_addressed_invitation(uuid,text,boolean)','1e644b1d'),
  ('private.my_space_lifecycle_status()','7c2bbd07'),
  ('private.qa_close_relationship_v2(uuid,text,text)','19d518f5'),
  ('private.qa_close_relationship_v2_core(uuid,text,text)','bbe1e4a3'),
  ('private.qa_find_my_addressed_invitation()','b0d101cd'),
  ('private.reject_personal_space_sharing()','edee5b03'),
  ('private.resolve_my_addressed_invitation(text)','88af462b'),
  ('private.special_date_check()','78964ce3'),
  ('public.get_home_snapshot_v2(date)','2793917a'),
  ('public.onespace_today(date)','6d32fd66'),
  ('public.search_everything(text,text,uuid)','b7768af4')
 ) e(name,hash) where left(md5(replace(pg_get_functiondef(e.name::regprocedure),E'\r','')),8)<>e.hash;
 if wrong is not null then raise exception 'Changed since 0363 was tested: %',wrong; end if;
end $$;

-- What the installed app (1.1.0) sees on Today, for every account.
create temp table before_0363(user_id uuid primary key, today jsonb) on commit drop;
create temp table counts_0363 on commit drop as select
 (select count(*) from public.spaces) spaces,(select count(*) from public.space_members) members,
 (select count(*) from public.space_invitations) invitations,
 (select count(*) from public.space_special_dates) dates;
do $$
declare u uuid; t jsonb;
begin
 for u in select id from auth.users loop
  perform set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
  perform set_config('request.jwt.claim.sub',u::text,true);
  perform set_config('role','authenticated',true);
  t:=public.onespace_today(current_date);
  perform set_config('role','none',true);
  insert into before_0363 values(u,t);
 end loop;
end $$;

\i supabase/schema/0363_own_space_from_the_start.sql

insert into supabase_migrations.schema_migrations(version,name,statements)
values(to_char(now() at time zone 'utc','YYYYMMDDHH24MISS'),'own_space_from_the_start_0363',
 array['see supabase/schema in the repository']);

-- Nothing is kept unless the result is what runs in QA.
do $$
declare v text; r record; t jsonb; mine jsonb; wrong text; solo uuid; moved boolean;
 tried int:=0; kept int:=0;
begin
 select count(*)||' '||md5(string_agg(p.oid::regprocedure::text||md5(replace(pg_get_functiondef(p.oid),E'\r','')),','
   order by p.oid::regprocedure::text collate "C")) into v
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname in ('public','private') and p.proname in ('get_home_snapshot_v2','onespace_today','onespace_my_today',
   'accept_invitation','create_addressed_invitation','qa_close_relationship_v2','qa_close_relationship_v2_core',
   'qa_find_my_addressed_invitation','resolve_my_addressed_invitation','reject_personal_space_sharing','special_date_check',
   'my_space_lifecycle_status','search_everything','home_snapshot','today_payload','lock_people','own_solo_space',
   'is_paired','close_solo_space','leave_empty_space');
 if v<>'26 e49f7c72e2bba0a337e30a950c70dbba' then raise exception 'Different from QA'; end if;
 if has_function_privilege('anon','public.onespace_my_today(date)','execute')
  or has_function_privilege('anon','public.leave_empty_space()','execute')
  or has_function_privilege('authenticated','private.close_solo_space(uuid,uuid)','execute')
  or not has_function_privilege('authenticated','public.onespace_my_today(date)','execute')
  or not has_function_privilege('authenticated','public.leave_empty_space()','execute') then
  raise exception 'Permissions differ from QA'; end if;
 if exists(select 1 from counts_0363 c where (c.spaces,c.members,c.invitations,c.dates) is distinct from
   ((select count(*) from public.spaces),(select count(*) from public.space_members),
    (select count(*) from public.space_invitations),(select count(*) from public.space_special_dates))) then
  raise exception 'Existing rows changed'; end if;
 for r in select * from before_0363 loop
  perform set_config('request.jwt.claims',json_build_object('sub',r.user_id,'role','authenticated')::text,true);
  perform set_config('request.jwt.claim.sub',r.user_id::text,true);
  perform set_config('role','authenticated',true);
  t:=public.onespace_today(current_date);
  mine:=public.onespace_my_today(current_date);
  perform set_config('role','none',true);
  -- The installed app keeps everything it had.
  if (t is null)<>(r.today is null) then raise exception 'Today differs for the installed app'; end if;
  select string_agg(k.key,', ') into wrong from jsonb_each(coalesce(r.today,'{}')) k where t->k.key is distinct from k.value;
  if wrong is not null then raise exception 'Today differs for the installed app in: %',wrong; end if;
  if mine->>'space_id' is null then raise exception 'The new app would have no space for someone'; end if;
  -- Someone alone in a shared space can move with everything they saved. Tried and undone.
  solo:=private.own_solo_space(r.user_id);
  if solo is not null then
   tried:=tried+1;
   begin
    moved:=private.close_solo_space(r.user_id,solo);
    raise exception 'undo' using errcode='OS364';
   exception when sqlstate 'OS364' then null; end;
   if not moved then kept:=kept+1; end if;
  end if;
 end loop;
 if kept>0 then raise exception '% of % people alone in a shared space cannot be moved',kept,tried; end if;
 raise notice 'Checked % accounts; % people can move with everything they saved',(select count(*) from before_0363),tried;
end $$;
