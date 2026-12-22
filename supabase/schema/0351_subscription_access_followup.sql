-- Custom gestures and days off are saved content, unlike automatic history
-- from completing an existing activity. Preserve edits to existing rows.
create trigger subscription_new_item after insert on public.gesture_templates
 for each row execute function private.require_subscription_for_new_item();
create trigger subscription_new_item after insert on public.personal_days_off
 for each row execute function private.require_subscription_for_new_item();

-- Show the actual end of a lapsed paid period, not an earlier free grant.
create or replace function private.current_subscription()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb; actor uuid:=auth.uid(); last_paid private.subscription_receipts;
begin
 if actor is null then raise exception 'Sign in required' using errcode='42501'; end if;
 select private.subscription_status(actor) || jsonb_build_object(
  'qa',r.qa,'server_time',now(),'monthly_cents',t.monthly_cents,'annual_cents',t.annual_cents)
 into result from private.subscription_rollout r
 cross join lateral(select * from private.subscription_terms order by revision desc limit 1) t;
 if result->>'state'='expired' and result->>'simulation' is null then
   select * into last_paid from private.subscription_receipts
    where user_id=actor and ends_at<=now() and ends_at>(result->>'ends_at')::timestamptz
    order by ends_at desc limit 1;
   if found then
     result:=result||jsonb_build_object('starts_at',last_paid.starts_at,
       'ends_at',last_paid.ends_at,'store',last_paid.store,'plan',last_paid.plan);
   end if;
 end if;
 return result;
end $$;
notify pgrst,'reload schema';
