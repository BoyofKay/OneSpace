-- D220. Founder years can start before the general subscription rollout.
-- Installing this starts nothing. founders_at stays null until the owner approves
-- a start. Everyone else remains 'disabled' (no screen, no limit) until rollout_at.
-- The later general rollout never moves or restarts a running Founder year.
alter table private.subscription_rollout add column founders_at timestamptz;

create or replace function private.own_subscription(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path='' set timezone='UTC' as $$
declare
 cfg private.subscription_rollout; offer private.subscription_terms;
 sim private.subscription_simulations; paid private.subscription_receipts;
 anchor timestamptz; expiry timestamptz; is_founder boolean; state text;
 founders_from timestamptz; general boolean;
 plan_name text; vendor text; renew boolean:=false; duration int;
begin
 select * into strict cfg from private.subscription_rollout;
 general:=coalesce(cfg.rollout_at<=now(),false);
 -- least() ignores nulls. Everyone's start also starts any remaining Founder.
 founders_from:=least(cfg.founders_at,cfg.rollout_at);
 if not general and coalesce(founders_from>now(),true) then
    return jsonb_build_object('state','disabled','can_create',true);
 end if;
 select u.created_at, exists(
   select 1 from private.app_founders f where f.user_id=u.id)
   or (u.email_confirmed_at is not null and private.is_website_founder(u.email))
 into anchor,is_founder from auth.users u where u.id=p_user and u.deleted_at is null;
 if not found then
   if not general then return jsonb_build_object('state','disabled','can_create',true); end if;
   return jsonb_build_object('state','expired','can_create',false);
 end if;
 if not general and not is_founder then
   return jsonb_build_object('state','disabled','can_create',true);
 end if;
 anchor:=greatest(anchor,case when is_founder then founders_from else cfg.rollout_at end);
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
 if expiry<=now() then
   -- Never lock a Founder while everyone else still has open access.
   if not general then return jsonb_build_object('state','disabled','can_create',true); end if;
   state:='expired'; renew:=false;
 end if;
 return jsonb_build_object('state',state,'trial_days',duration,'starts_at',anchor,'ends_at',expiry,
   'plan',plan_name,'store',vendor,'auto_renew',renew,'simulation',sim.scenario,'can_create',expiry>now());
end $$;
revoke all on function private.own_subscription(uuid) from public,anon,authenticated;
notify pgrst,'reload schema';
