-- QA ONLY. Not part of a production rollout. Requires QA's demo/test harness.
-- Never allow a customer request to set a real entitlement or another account.
do $$
declare d text;
begin
 if to_regprocedure('private.demo_reset(text)') is null then raise exception 'QA demo project required'; end if;
 d:=pg_get_functiondef('private.demo_reset(text)'::regprocedure);
 if position('''2026-11-30''' in d)>0 then
   execute replace(d,'''2026-11-30''','''2026-12-22''');
 end if;
 update private.subscription_rollout set qa=true,rollout_at=clock_timestamp()
  where rollout_at is null and not qa;
 if not found then raise exception 'Cannot reset an existing rollout'; end if;
end $$;

create function private.simulate_subscription(p_action text)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare actor uuid:=auth.uid(); s private.subscription_simulations; days integer;
begin
 if actor is null or not exists(select 1 from private.subscription_rollout where qa and rollout_at<=now()) then
   raise exception 'Not allowed' using errcode='42501';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(actor::text,349));
 if p_action='reset' then
   delete from private.subscription_simulations where user_id=actor;
   return private.current_subscription();
 end if;
 select trial_days into strict days from private.subscription_terms order by revision desc limit 1;
 select * into s from private.subscription_simulations where user_id=actor;
 s.user_id:=actor;
 if p_action in ('monthly','annual','founder','trial','expire') then
   s.trial_days:=days;
   s.starts_at:=now();
   s.ends_at:=now() + case p_action when 'trial' then make_interval(days=>days)
    when 'monthly' then interval '1 month' when 'expire' then interval '0' else interval '1 year' end;
   if p_action in ('monthly','annual') then
     s.previous_plan:=p_action; s.previous_end:=s.ends_at; s.auto_renew:=true;
   elsif p_action<>'expire' then
     s.previous_plan:=null; s.previous_end:=null; s.auto_renew:=false;
   else
     s.auto_renew:=coalesce(s.auto_renew,false);
   end if;
 elsif p_action='cancel' then
   if s.previous_plan is null or s.ends_at<=now() then return private.current_subscription(); end if;
   s.auto_renew:=false;
 elsif p_action='restore' then
   if s.previous_plan is null or s.previous_end<=now() then return private.current_subscription(); end if;
   s.ends_at:=s.previous_end;
 else
   raise exception 'Unknown QA action' using errcode='22023';
 end if;
 s.scenario:=p_action;
 insert into private.subscription_simulations select s.* on conflict(user_id) do update set
   scenario=excluded.scenario,starts_at=excluded.starts_at,ends_at=excluded.ends_at,
   previous_plan=excluded.previous_plan,previous_end=excluded.previous_end,auto_renew=excluded.auto_renew,
   trial_days=excluded.trial_days;
 return private.current_subscription();
end $$;
revoke all on function private.simulate_subscription(text) from public,anon;
grant execute on function private.simulate_subscription(text) to authenticated;
create function public.qa_subscription_action(p_action text)
returns jsonb language sql volatile security invoker set search_path='' as $$
 select private.simulate_subscription(p_action)
$$;
revoke all on function public.qa_subscription_action(text) from public,anon;
grant execute on function public.qa_subscription_action(text) to authenticated;
notify pgrst,'reload schema';
