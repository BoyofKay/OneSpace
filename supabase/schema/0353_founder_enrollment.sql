-- D194. QA and Production, independently. Requires 0352, not billing.
-- No start on install, launch, sign-up, dashboard view or cap change.
set local lock_timeout = '5s';
select pg_advisory_xact_lock(1500500);

create table private.founder_enrollment (
  singleton boolean primary key default true check (singleton),
  member_limit integer not null default 500 check (member_limit between 1 and 500),
  started_at timestamptz,
  ends_at timestamptz,
  revision integer not null default 1,
  retired integer not null default 0 check (retired >= 0),
  previous_definitions jsonb not null,
  check ((started_at is null) = (ends_at is null)),
  check (ends_at > started_at)
);
create table private.founder_enrollment_changes (
  revision integer primary key,
  changed_at timestamptz not null default clock_timestamp(),
  changed_by text not null,
  action text not null check (action in ('limit','start')),
  previous_limit integer not null,
  member_limit integer not null,
  started_at timestamptz,
  ends_at timestamptz
);
alter table private.founder_enrollment enable row level security;
alter table private.founder_enrollment_changes enable row level security;
revoke all on private.founder_enrollment, private.founder_enrollment_changes from public, anon, authenticated;

insert into private.founder_enrollment(previous_definitions)
values (jsonb_build_object(
  'app', pg_get_functiondef('private.founder_offer_on_signup()'::regprocedure),
  'website', pg_get_functiondef('public.founder_confirm(text)'::regprocedure)
));
do $$
begin
  if not exists (select from private.mobile_ops_baseline where environment in ('qa','production'))
     or not exists (select from private.support_ops_key where id = 1 and key_sha256 is not null)
     or private.founder_people_count() > 500 then
    raise exception 'Verify environment, operations key and Founder count before migrating';
  end if;
end $$;

-- A confirmed app-only award still consumes its place after account deletion.
-- Keep only a total. Website awards are already counted through founder_members.
create function private.count_retired_founder()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.source = 'app' and not private.is_website_founder(old.email_norm) then
    perform pg_advisory_xact_lock(1500500);
    update private.founder_enrollment set retired = retired + 1 where singleton;
  end if;
  return old;
end $$;
revoke all on function private.count_retired_founder() from public, anon, authenticated;
create trigger count_retired_founder after delete on private.app_founders
  for each row execute function private.count_retired_founder();

-- Take the same transaction lock for signup, website confirmation and controls.
-- Count outstanding app offers against the cap. Confirmation honors that offer
-- even after the deadline. A confirmed website Founder already owns a place.
create function private.new_founder_available()
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  settings private.founder_enrollment;
  occupied integer;
begin
  perform pg_advisory_xact_lock(1500500);
  select * into strict settings from private.founder_enrollment where singleton;
  occupied := private.founder_people_count() + settings.retired;
  return occupied < settings.member_limit and
    (settings.ends_at is null or clock_timestamp() < settings.ends_at);
end $$;
revoke all on function private.new_founder_available() from public, anon, authenticated;

CREATE OR REPLACE FUNCTION private.founder_offer_on_signup()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  -- A client may send user_metadata.founder=true in its signup payload.
  -- Clear client assertions and set the email-template hint from the server.
  new.raw_user_meta_data := coalesce(new.raw_user_meta_data, '{}'::jsonb) - 'founder';
  new.raw_app_meta_data := coalesce(new.raw_app_meta_data, '{}'::jsonb) - 'onespace_founder_offer';
  begin
    -- All app signup allocations serialize on this lock.
    perform pg_catalog.pg_advisory_xact_lock(1500500);
    if new.email is not null and (
         private.is_website_founder(new.email)
         or private.new_founder_available()) then
      new.raw_user_meta_data := new.raw_user_meta_data || jsonb_build_object('founder', true);
      new.raw_app_meta_data := new.raw_app_meta_data || jsonb_build_object('onespace_founder_offer', true);
    end if;
  exception when others then
    null;  -- A badge error must never prevent ordinary account registration.
  end;
  return new;
end $function$;
revoke all on function private.founder_offer_on_signup() from public, anon, authenticated;

-- Preserve the existing API grants and email response. First members and
-- invited partners both need an individual place. A closed offer waitlists.
CREATE OR REPLACE FUNCTION public.founder_confirm(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  m private.founder_members;
  c private.founder_couples;
  first_m private.founder_members;
  v_new boolean := false;
  v_num int;
  v_eligible boolean;
  v_partner_joined boolean := false;
begin
  if coalesce(p_token, '') !~ '^[0-9a-f]{48}$' then return jsonb_build_object('status', 'invalid'); end if;
  -- Check possession before taking the global lock. Re-read under lock so a
  -- replay cannot create a second group or use an already rotated token.
  if not exists (select from private.founder_members where token_hash =
    encode(extensions.digest(p_token, 'sha256'), 'hex')) then
    return jsonb_build_object('status', 'invalid');
  end if;
  perform pg_advisory_xact_lock(1500500);
  select * into m from private.founder_members where token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex') for update;
  if not found then return jsonb_build_object('status', 'invalid'); end if;
  if m.confirmed_at is null then
    if m.token_expires_at <= clock_timestamp() then return jsonb_build_object('status', 'expired', 'language', m.language); end if;
    perform pg_advisory_xact_lock(hashtext('onespace_founder_number'));
    -- A reserved or confirmed app place for this email is already counted.
    v_eligible := exists(select from private.app_founders a where a.email_norm=m.email_norm)
      or exists(select from auth.users u where u.email_confirmed_at is null
        and lower(btrim(u.email))=m.email_norm and u.raw_app_meta_data->>'onespace_founder_offer'='true')
      or private.new_founder_available();
    if m.invite_code_used is not null then
      select * into c from private.founder_couples where invite_code = m.invite_code_used;
      if found and (c.status <> 'founder' or v_eligible) and (select count(*) from private.founder_members where couple_id = c.id and confirmed_at is not null) < 2 then
        update private.founder_members set couple_id = c.id, role = 'partner', confirmed_at = now(), updated_at = now()
          where id = m.id returning * into m;
        v_partner_joined := true;
      else
        c := null;
      end if;
    end if;
    if m.confirmed_at is null then
      select coalesce(max(founder_number), 0) into v_num from private.founder_couples;
      insert into private.founder_couples(founder_number, status, invite_code)
        values (case when v_eligible then v_num + 1 end, case when v_eligible then 'founder' else 'waitlist' end,
                encode(extensions.gen_random_bytes(6), 'hex'))
        returning * into c;
      update private.founder_members set couple_id = c.id, role = 'first', confirmed_at = now(), updated_at = now()
        where id = m.id returning * into m;
    end if;
    v_new := true;
  else
    select * into c from private.founder_couples where id = m.couple_id;
  end if;
  if v_partner_joined then
    select * into first_m from private.founder_members where couple_id = c.id and role = 'first' and confirmed_at is not null limit 1;
  end if;
  return jsonb_build_object('status', case when v_new then 'confirmed' else 'already' end,
    'member_id', m.id, 'email', m.email, 'name', m.name, 'language', m.language, 'role', m.role, 'unsub', m.unsub_token,
    'founder_number', c.founder_number,
    'couple_status', c.status, 'invite_code', c.invite_code,
    'couple_full', (select count(*) from private.founder_members where couple_id = c.id and confirmed_at is not null) >= 2,
    'partner_joined', v_partner_joined,
    'first_member', case when first_m.id is null then null else jsonb_build_object('member_id', first_m.id, 'email', first_m.email,
       'name', first_m.name, 'language', first_m.language, 'unsub', first_m.unsub_token, 'unsubscribed', first_m.unsubscribed_at is not null) end);
end $function$;

-- Access-authenticated worker, environment pinned by 0352. Never return
-- emails, auth IDs or operational credentials. Only settings edits are logged.
create function public.ops_founder_enrollment(
  p_key text, p_by text, p_environment text, p_action text, p_limit integer, p_revision integer
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  target text;
  expected text;
  cfg private.founder_enrollment;
  occupied integer;
  reserved integer;
  previous_limit integer;
  as_of timestamptz;
  state text;
begin
  select environment into strict target from private.mobile_ops_baseline;
  select key_sha256 into expected from private.support_ops_key where id=1;
  if target is distinct from p_environment or expected is null
     or length(coalesce(p_key,'')) not between 32 and 512
     or length(btrim(coalesce(p_by,''))) not between 1 and 200
     or encode(extensions.digest(p_key,'sha256'),'hex') is distinct from expected then
    raise exception 'Not allowed' using errcode='42501';
  end if;
  if p_action is null or p_action not in ('status','limit','start')
     or (p_action <> 'limit' and p_limit is not null)
     or (p_action = 'status' and p_revision is not null) then
    raise exception 'Invalid action' using errcode='22023';
  end if;

  perform pg_advisory_xact_lock(1500500);
  select * into strict cfg from private.founder_enrollment where singleton;
  select private.founder_people_count() + cfg.retired, (
    select count(*) from auth.users u where u.email_confirmed_at is null
      and u.raw_app_meta_data->>'onespace_founder_offer'='true'
      and not private.is_website_founder(u.email)
  ) into occupied, reserved;
  as_of := clock_timestamp();
  if p_action <> 'status' then
    if p_revision is distinct from cfg.revision then
      raise exception 'Refresh settings' using errcode='40001';
    end if;
    previous_limit := cfg.member_limit;
    if p_action='limit' then
      if p_limit is null or p_limit not between greatest(1, occupied) and 500 then
        raise exception 'Invalid limit' using errcode='22023';
      end if;
      cfg.member_limit := p_limit;
    else
      if cfg.started_at is not null or occupied >= cfg.member_limit then
        raise exception 'Window already started or full' using errcode='40001';
      end if;
      cfg.started_at := as_of;
      -- Calendar arithmetic in the business timezone (including month-end).
      cfg.ends_at := ((as_of at time zone 'Asia/Riyadh') + interval '1 month') at time zone 'Asia/Riyadh';
    end if;
    update private.founder_enrollment set member_limit=cfg.member_limit,
      started_at=cfg.started_at, ends_at=cfg.ends_at, revision=revision+1
      where singleton returning * into strict cfg;
    insert into private.founder_enrollment_changes
      (revision,changed_by,action,previous_limit,member_limit,started_at,ends_at)
    values (cfg.revision,p_by,p_action,previous_limit,cfg.member_limit,cfg.started_at,cfg.ends_at);
  end if;
  state := case when cfg.ends_at <= as_of then 'ended'
                when occupied >= cfg.member_limit then 'full' else 'open' end;
  return jsonb_build_object(
    'environment',target,'limit',cfg.member_limit,'used',occupied,
    'confirmed',occupied-reserved,'pending',reserved,
    'remaining',case when state='open' then cfg.member_limit-occupied else 0 end,
    'started_at',cfg.started_at,'ends_at',cfg.ends_at,'revision',cfg.revision,
    'status',state,'server_time',as_of);
end $$;
revoke all on function public.ops_founder_enrollment(text,text,text,text,integer,integer)
  from public, anon, authenticated;
grant execute on function public.ops_founder_enrollment(text,text,text,text,integer,integer) to anon;
