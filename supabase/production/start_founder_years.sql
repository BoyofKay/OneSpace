-- PRODUCTION SWITCH. Run once, only after the owner approves the start (D219).
-- Needs 0348, 0350, 0351 and 0356. Never apply 0349 to Production.
-- Starts the free year for Founder accounts only. Nobody else is affected.
do $$
begin
 update private.subscription_rollout set founders_at=now()
  where founders_at is null and rollout_at is null and not qa
  and exists(select 1 from private.mobile_ops_baseline where environment='production');
 if not found then raise exception 'Already started, or not Production'; end if;
end $$;
