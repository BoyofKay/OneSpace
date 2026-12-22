-- D192. Lifecycle data is isolated from private/shared content. No production
-- activation here. A separate, dated rollout must be approved per environment.
create table private.subscription_rollout (
 singleton boolean primary key default true check(singleton),
 rollout_at timestamptz, qa boolean not null default false,
 admin_digest text check (admin_digest ~ '^[0-9a-f]{64}$')
);
insert into private.subscription_rollout(singleton) values(true);
create table private.subscription_terms (
 revision integer generated always as identity primary key,
 changed_at timestamptz not null default clock_timestamp(),
 changed_by text not null check(length(changed_by) between 1 and 200),
 trial_days integer not null check(trial_days between 1 and 365),
 monthly_cents integer not null check(monthly_cents between 1 and 999999),
 annual_cents integer not null check(annual_cents between 1 and 999999)
);
insert into private.subscription_terms(changed_by,trial_days,monthly_cents,annual_cents)
 values ('Initial offer',30,399,2999);
create table private.subscription_accounts (
 user_id uuid primary key references auth.users(id) on delete cascade,
 store_account uuid not null unique default gen_random_uuid()
);
-- No receipt is trusted from a device. Only the verifier writes these rows.
create table private.subscription_receipts (
 store text not null check(store in ('google','apple')),
 store_reference text not null check(length(store_reference) between 1 and 4096),
 user_id uuid not null references auth.users(id) on delete cascade,
 plan text not null check(plan in ('monthly','annual')),
 starts_at timestamptz not null,
 ends_at timestamptz not null,
 auto_renew boolean not null,
 checked_at timestamptz not null default now(),
 primary key (store,store_reference)
);
create index subscription_receipts_user on private.subscription_receipts(user_id, ends_at desc);
create table private.subscription_simulations (
 user_id uuid primary key references auth.users(id) on delete cascade,
 scenario text not null check(scenario in ('trial','founder','expire','monthly','annual','cancel','restore')),
 starts_at timestamptz not null,
 ends_at timestamptz not null,
 trial_days int not null,
 previous_plan text check(previous_plan in ('monthly','annual')),
 previous_end timestamptz,
 auto_renew boolean not null default false
);
do $$
declare t text;
begin
 foreach t in array array['subscription_rollout','subscription_terms','subscription_accounts',
 'subscription_receipts','subscription_simulations'] loop
   execute format('alter table private.%I enable row level security',t);
   execute format('revoke all on private.%I from public,anon,authenticated,service_role',t);
 end loop;
end $$;

-- A previous trial never shrinks, increases or restarts on settings edits,
-- reinstall, acceptance of new terms, switching phones, or changing partners.
create function private.own_subscription(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path='' set timezone='UTC' as $$
declare
 cfg private.subscription_rollout; offer private.subscription_terms;
 sim private.subscription_simulations; paid private.subscription_receipts;
 anchor timestamptz; expiry timestamptz; is_founder boolean; state text;
 plan_name text; vendor text; renew boolean:=false; duration int;
begin
 select * into strict cfg from private.subscription_rollout;
 if cfg.rollout_at is null or cfg.rollout_at > now() then
    return jsonb_build_object('state','disabled','can_create',true);
 end if;
 select greatest(u.created_at,cfg.rollout_at), exists(
   select 1 from private.app_founders f where f.user_id=u.id)
   or (u.email_confirmed_at is not null and private.is_website_founder(u.email))
 into anchor,is_founder from auth.users u where u.id=p_user and u.deleted_at is null;
 if not found then return jsonb_build_object('state','expired','can_create',false); end if;
 select * into strict offer from private.subscription_terms
  where changed_at <= anchor or revision=1 order by revision desc limit 1;
 duration:=offer.trial_days;
 if cfg.qa then
   select * into sim from private.subscription_simulations where user_id=p_user;
 end if;
 if sim.user_id is not null then
   anchor:=sim.starts_at; expiry:=sim.ends_at; duration:=sim.trial_days;
   state:=case when sim.scenario in ('trial','founder') then sim.scenario
               when sim.scenario='expire' then 'expired' else 'active' end;
   if state='active' then plan_name:=sim.previous_plan; vendor:='qa'; renew:=sim.auto_renew; end if;
 else
   select * into paid from private.subscription_receipts
     where user_id=p_user and starts_at<=now() and ends_at>now()
     order by ends_at desc limit 1;
   if paid.user_id is not null then
     anchor:=paid.starts_at; expiry:=paid.ends_at; plan_name:=paid.plan;
     vendor:=paid.store; renew:=paid.auto_renew; state:='active';
   elsif is_founder then
     expiry:=anchor + interval '1 year'; state:='founder';
   else
     expiry:=anchor + make_interval(days=>duration); state:='trial';
   end if;
 end if;
 if expiry<=now() then state:='expired'; renew:=false; end if;
 return jsonb_build_object('state',state,'trial_days',duration,'starts_at',anchor,'ends_at',expiry,
   'plan',plan_name,'store',vendor,'auto_renew',renew,'simulation',sim.scenario,'can_create',expiry>now());
end $$;
revoke all on function private.own_subscription(uuid) from public,anon,authenticated;

-- Read the current pair every time. No copying of permissions, subscriptions,
-- identities, purchase details or personal data from one account to another.
create function private.subscription_status(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare mine jsonb:=private.own_subscription(p_user); partner_id uuid; other jsonb;
begin
 if mine->>'state' in ('trial','expired') and mine->>'simulation' is null then
   select b.user_id into partner_id from public.space_members a
    join public.space_members b on b.space_id=a.space_id and b.user_id<>a.user_id
    join public.spaces s on s.id=a.space_id
    where a.user_id=p_user and s.personal_owner is null
     and (select count(*) from public.space_members m where m.space_id=a.space_id)=2
    limit 1;
   if partner_id is not null then
     other:=private.own_subscription(partner_id);
     if other->>'state' in ('active','founder')
         and (mine->>'ends_at')::timestamptz < (other->>'ends_at')::timestamptz then
       mine:=mine || jsonb_build_object('state','partner','can_create',true,
        'ends_at',other->'ends_at','starts_at',other->'starts_at',
        'store',null,'plan',null,'auto_renew',false);
     end if;
   end if;
 end if;
 return mine;
end $$;
revoke all on function private.subscription_status(uuid) from public,anon,authenticated;

create function private.current_subscription()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb; actor uuid:=auth.uid();
begin
 if actor is null then raise exception 'Sign in required' using errcode='42501'; end if;
 select private.subscription_status(actor) || jsonb_build_object(
  'qa',r.qa,'server_time',now(),'monthly_cents',t.monthly_cents,'annual_cents',t.annual_cents)
 into result from private.subscription_rollout r
 cross join lateral(select * from private.subscription_terms order by revision desc limit 1) t;
 return result;
end $$;
revoke all on function private.current_subscription() from public,anon;
grant execute on function private.current_subscription() to authenticated;
create function public.my_subscription()
returns jsonb language sql stable security invoker set search_path='' as $$
 select private.current_subscription()
$$;
revoke all on function public.my_subscription() from public,anon;
grant execute on function public.my_subscription() to authenticated;

-- Only successful new INSERTs. ON CONFLICT DO UPDATE, editing, completing,
-- restoring and deleting existing items stay subject to their existing rules.
-- AFTER also covers insertions in privileged save RPCs run on a user's behalf.
create function private.require_subscription_for_new_item()
returns trigger language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();
begin
 if actor is not null and not coalesce((private.subscription_status(actor)->>'can_create')::boolean,false) then
   raise exception 'Subscribe to create new items. Your existing items are still available.'
      using errcode='P0001', detail='subscription_required';
 end if;
 return new;
end $$;
revoke all on function private.require_subscription_for_new_item() from public,anon,authenticated;
do $$
declare t text;
begin
 foreach t in array array[
 'activities','activity_components','activity_comments',
 'counter_timelines','couple_letters','daily_checkins','gesture_schedules','goals','items_to_sort',
 'memories','memory_photos','note_images','notes','occasion_budget_items','occasion_plan_steps',
 'occasion_plans','occasion_proposals','partner_checkin_requests','partner_gestures','place_visits',
 'places','reminders','saved_contacts','scrapbook_pages','shared_experience_comments',
 'shared_experience_reviews','shared_experiences','shared_trips','space_counters','space_events',
 'space_special_dates','space_tags','task_checklist_items','tasks','trip_attachments',
 'trip_flight_options','trip_items','trip_messages'
 ] loop
   execute format('create trigger subscription_new_item after insert on public.%I
    for each row execute function private.require_subscription_for_new_item()',t);
 end loop;
end $$;
-- Keep download/delete, support screenshots and lifecycle operations available.
create policy subscription_new_upload on storage.objects as restrictive for insert to authenticated
 with check (bucket_id not in ('onespace-activity-media','onespace-activity-voice',
 'onespace-trip-documents','onespace-memory-photos','onespace-note-images','onespace-share-in',
 'onespace-private-note-images','onespace-private-memory-photos','onespace-private-trip-documents',
 'onespace-private-share-in','onespace-private-activity-media','onespace-private-activity-voice')
 or (select (private.current_subscription()->>'can_create')::boolean));

-- No private-schema access is granted to anonymous API clients. This one
-- audited endpoint accepts only a server-side administrator key. QA can use
-- the existing QA operations binding. Production needs its own distinct key.
create function public.ops_subscription_settings(
 p_key text,p_by text,p_trial_days integer,p_monthly_cents integer,p_annual_cents integer,p_revision integer
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
 cfg private.subscription_rollout; current_terms private.subscription_terms; expected text;
 totals jsonb; recent jsonb;
begin
 select * into strict cfg from private.subscription_rollout;
 expected:=cfg.admin_digest;
 if expected is null and cfg.qa then
   select key_sha256 into expected from private.support_ops_key where id=1;
 end if;
 if expected is null or length(coalesce(p_key,'')) not between 32 and 512
  or encode(extensions.digest(p_key,'sha256'),'hex') is distinct from expected then
   raise exception 'Not allowed' using errcode='42501';
 end if;
 if num_nonnulls(p_trial_days,p_monthly_cents,p_annual_cents,p_revision)>0 then
   if num_nonnulls(p_trial_days,p_monthly_cents,p_annual_cents,p_revision)<>4
    or p_trial_days not between 1 and 365 or p_monthly_cents not between 1 and 999999
    or p_annual_cents not between 1 and 999999 or length(btrim(coalesce(p_by,''))) not between 1 and 200 then
    raise exception 'Invalid subscription settings' using errcode='22023';
   end if;
   perform 1 from private.subscription_rollout for update;
   select * into strict current_terms from private.subscription_terms order by revision desc limit 1;
   if current_terms.revision<>p_revision then raise exception 'Settings changed' using errcode='40001'; end if;
   if (p_trial_days,p_monthly_cents,p_annual_cents) is distinct from
     (current_terms.trial_days,current_terms.monthly_cents,current_terms.annual_cents) then
     insert into private.subscription_terms(changed_by,trial_days,monthly_cents,annual_cents)
     values(btrim(p_by),p_trial_days,p_monthly_cents,p_annual_cents);
   end if;
 end if;
 select * into strict current_terms from private.subscription_terms order by revision desc limit 1;
 with stats as materialized (
  select private.subscription_status(u.id) s from auth.users u
   where u.deleted_at is null and not coalesce(u.is_anonymous,false)
 )
 select jsonb_build_object(
  'trial',count(*) filter(where s->>'state'='trial'),
  'founder',count(*) filter(where s->>'state'='founder'),
  'active',count(*) filter(where s->>'state'='active'),
  'partner',count(*) filter(where s->>'state'='partner'),
  'expired',count(*) filter(where s->>'state'='expired'),
  'monthly',count(*) filter(where s->>'state'='active' and s->>'plan'='monthly'),
  'annual',count(*) filter(where s->>'state'='active' and s->>'plan'='annual'),
  'expiring_7d',count(*) filter(where (s->>'ends_at')::timestamptz>now()
                and (s->>'ends_at')::timestamptz<=now()+interval '7 days')
 ) into totals from stats;
 select jsonb_agg(to_jsonb(h) order by revision desc) into recent from
  (select * from private.subscription_terms order by revision desc limit 12) h;
 return to_jsonb(current_terms) || jsonb_build_object('rollout_at',cfg.rollout_at,'qa',cfg.qa,
  'counts',totals,'history',recent);
end $$;
revoke all on function public.ops_subscription_settings(text,text,integer,integer,integer,integer)
 from public,authenticated;
grant execute on function public.ops_subscription_settings(text,text,integer,integer,integer,integer) to anon;
notify pgrst,'reload schema';
