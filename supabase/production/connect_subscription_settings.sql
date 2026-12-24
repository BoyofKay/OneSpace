-- PRODUCTION. Run once. Approved by the owner on 24 Dec 2026 (D231).
-- Lets the Command Center open the subscription settings with the support key it already has.
-- Copies that key's stored fingerprint once. If the support key is ever changed, change admin_digest too,
-- or the old key keeps working here. Starts nothing: rollout_at and founders_at must still be empty.
do $$
begin
 update private.subscription_rollout r set admin_digest=k.key_sha256
  from private.support_ops_key k
  where k.id=1 and r.admin_digest is null and not r.qa
  and r.rollout_at is null and r.founders_at is null
  and exists(select 1 from private.mobile_ops_baseline where environment='production');
 if not found then raise exception 'Already connected, already started, or not Production'; end if;
end $$;
