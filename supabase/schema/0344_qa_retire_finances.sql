-- 0344 (30 Nov 2026, D151): retire Finances for good. QA ONLY (ugwrpeduzyzrujkizqfo).
-- Owner: "I want to retire the finances module for good … remove it from both QA and
-- production … remove the module, the tables …". Production never had Finances
-- (no fin_ tables there), so this file is QA only. Destructive: the QA Finances
-- test rows go for good (owner approved, 30 Nov 2026). Apply only after the owner
-- has installed the app without Finances (qa-0.1.495).
--
-- Undoes 0325-0336, the Finances half of 0339 (fin_snapshot) and 0343; those
-- files stay in the repository as history. Kept: 0337/0338/0339 non-Finances parts.

-- 1. Scheduled exchange-rate jobs
select cron.unschedule(jobid) from cron.job where jobname in ('onespace-fin-fx-request', 'onespace-fin-fx-collect');

-- 2. Finances rows kept in shared tables
delete from public.reminders where source_kind in ('finance', 'finance_share');
delete from public.record_action_history where record_kind = 'fin_item';
delete from public.space_notifications where object_kind = 'finance';
drop policy if exists "QA owner reads finance item history" on public.record_action_history;

-- 3. The allowed values no longer include Finances
alter table public.reminders drop constraint reminders_source_kind_check;
alter table public.reminders add constraint reminders_source_kind_check
  check (source_kind = any (array['task','calendar','occasion','activity','trip','note']));
alter table public.record_action_history drop constraint record_action_history_record_kind_check;
alter table public.record_action_history add constraint record_action_history_record_kind_check
  check (record_kind = any (array['note','task','goal','memory','event','reminder','occasion','experience',
    'trip','contact','checkin','checkin_request','experience_comment','sort_item','activity']));
alter table public.space_notifications drop constraint space_notifications_object_kind_check;
alter table public.space_notifications add constraint space_notifications_object_kind_check
  check (object_kind = any (array['activity','letter','calendar','gesture','note','checkin','checkin_request',
    'experience','trip','occasion','task','reminder','scrapbook','memory','space','place','counter']));

-- 4. Shared functions without their Finances lines
do $fx$
declare def text; before text;
begin
  def := pg_get_functiondef('private.reminder_validate_source()'::regprocedure);
  before := def;
  -- Line by line (a dry run showed a looser pattern removes too much): the two
  -- personal Finances branches, and the shared-space refusal of Finances.
  def := regexp_replace(def,
    '\n[ ]*elsif new\.source_kind=''finance'' then\n[^\n]*\n[^\n]*\n[^\n]*into allowed;'
    || '\n[ ]*elsif new\.source_kind=''finance_share'' then\n[^\n]*\n[^\n]*into allowed;', '');
  def := regexp_replace(def,
    '\n[ ]*elsif new\.source_kind in \(''finance'',''finance_share''\) then\n[^\n]*using errcode=''42501'';', '');
  if def = before or def ~ 'finance' or def !~ 'source_kind=''note''' then
    raise exception '0344: reminder_validate_source has an unexpected form';
  end if;
  execute def;

  def := pg_get_functiondef('private.retention_purge(boolean)'::regprocedure);
  before := def;
  def := replace(def, '(''fin_item'',''fin_items''),', '');
  if def = before then raise exception '0344: retention_purge has an unexpected form'; end if;
  execute def;

  def := pg_get_functiondef('private.retention_row_exists(text,uuid)'::regprocedure);
  before := def;
  def := replace(def, '''fin_items'',', '');
  if def = before then raise exception '0344: retention_row_exists has an unexpected form'; end if;
  execute def;
end $fx$;

-- 5. Tables (their policies, triggers and indexes go with them) and functions
do $drop$
declare r record;
begin
  for r in select n.nspname, c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname in ('public','private') and c.relkind = 'r' and c.relname like 'fin\_%' loop
    execute format('drop table %I.%I cascade', r.nspname, r.relname);
  end loop;
  for r in select p.oid::regprocedure::text sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('public','private') and p.proname like 'fin\_%' loop
    execute format('drop function %s cascade', r.sig);
  end loop;
end $drop$;

-- 6. Nothing of Finances is left
do $check$
declare n int;
begin
  select count(*) into n from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where s.nspname in ('public','private') and c.relname like 'fin\_%';
  if n > 0 then raise exception '0344: % Finances relations left', n; end if;
  select count(*) into n from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname in ('public','private') and (p.proname like 'fin\_%' or p.prosrc ~ 'fin_[a-z]' or p.prosrc ~ '''finance');
  if n > 0 then raise exception '0344: % functions still mention Finances', n; end if;
  select count(*) into n from cron.job where command ~* 'fin_|financ';
  if n > 0 then raise exception '0344: % Finances jobs left', n; end if;
end $check$;
