-- QA only. Rollback-only, no dependency on real Founder status. No content committed.
begin;
do $$
declare
 me uuid; peer uuid; founder uuid; j jsonb; initial_end timestamptz;
 row_id uuid; rejected boolean; info jsonb; key text:=gen_random_uuid()::text;
 rev integer; rollout timestamptz;
begin
 select rollout_at into strict rollout from private.subscription_rollout where qa;
 select a.user_id,b.user_id into strict me,peer from public.space_members a
  join public.space_members b on b.space_id=a.space_id and b.user_id<>a.user_id
  join public.spaces s on s.id=a.space_id and s.personal_owner is null
  where (select count(*) from public.space_members m where m.space_id=a.space_id)=2
  order by exists(select 1 from private.app_founders f where f.user_id=b.user_id) limit 1;
 select user_id into strict founder from private.app_founders limit 1;
 perform set_config('request.jwt.claim.sub',founder::text,true);
 perform public.qa_subscription_action('reset');
 j:=public.my_subscription();
 assert j->>'state'='founder' and (j->>'ends_at')::timestamptz=(j->>'starts_at')::timestamptz+interval '1 year','Founder calendar year';
 assert (j->>'starts_at')::timestamptz=greatest(rollout,(select created_at from auth.users where id=founder)), 'rollout anchor';
 perform set_config('request.jwt.claim.sub',me::text,true);
 j:=public.qa_subscription_action('trial');
 assert j->>'state'='trial' and (j->>'ends_at')::timestamptz=(j->>'starts_at')::timestamptz+make_interval(days=>(j->>'trial_days')::int),'trial duration';
 insert into public.notes(created_by,private_space_id,title,visibility)
    values(me,me,'Subscription regression','private') returning id into row_id;
 j:=public.qa_subscription_action('annual');
 initial_end:=(j->>'ends_at')::timestamptz;
 assert j->>'state'='active' and j->>'plan'='annual' and (j->>'auto_renew')::boolean;
 j:=public.qa_subscription_action('cancel');
 assert j->>'state'='active' and not (j->>'auto_renew')::boolean and (j->>'ends_at')::timestamptz=initial_end;
 j:=public.qa_subscription_action('expire');
 assert j->>'state'='expired' and not (j->>'can_create')::boolean;
 update public.notes set title='Still editable' where id=row_id;
 assert exists(select 1 from public.notes where id=row_id and title='Still editable');
 rejected:=false;
 begin
   insert into public.notes(created_by,private_space_id,title,visibility)
    values(me,me,'Should not be created','private');
 exception when sqlstate 'P0001' then rejected:=sqlerrm like 'Subscribe to create%';
 end;
 assert rejected,'new note should be blocked';
 delete from public.notes where id=row_id;
 assert found;
 j:=public.qa_subscription_action('restore');
 assert j->>'state'='active' and j->>'plan'='annual' and (j->>'ends_at')::timestamptz=initial_end and not (j->>'auto_renew')::boolean;
 j:=public.qa_subscription_action('monthly'); assert j->>'plan'='monthly';
 -- Prefer a non-Founder partner so this transaction also exercises sharing.
 perform set_config('request.jwt.claim.sub',peer::text,true);
 perform public.qa_subscription_action('reset');
 if private.own_subscription(peer)->>'state'='trial' then
   perform set_config('request.jwt.claim.sub',me::text,true);
   perform public.qa_subscription_action('annual');
   perform set_config('request.jwt.claim.sub',peer::text,true);
   j:=public.my_subscription();
   assert j->>'state'='partner' and j->>'plan' is null and j->>'store' is null,'covered without disclosing payer details';
   perform set_config('request.jwt.claim.sub',me::text,true);
   perform public.qa_subscription_action('expire');
   perform set_config('request.jwt.claim.sub',peer::text,true);
   assert public.my_subscription()->>'state'='trial','no permanent partner grant';
 end if;
 rejected:=false;
 begin perform public.ops_subscription_settings(key,'test',null,null,null,null);
 exception when insufficient_privilege then rejected:=true; end;
 assert rejected,'wrong admin key must fail';
 update private.subscription_rollout set admin_digest=encode(extensions.digest(key,'sha256'),'hex');
 info:=public.ops_subscription_settings(key,'test',null,null,null,null);
 rev:=(info->>'revision')::int;
 initial_end:=(public.my_subscription()->>'ends_at')::timestamptz;
 info:=public.ops_subscription_settings(key,'test',case when (info->>'trial_days')::int=37 then 38 else 37 end,401,3001,rev);
 assert (info->>'revision')::int>rev and (info->>'monthly_cents')::int=401;
 assert (public.my_subscription()->>'ends_at')::timestamptz=initial_end,'fixed original offer';
 rejected:=false;
 begin perform public.ops_subscription_settings(key,'test',25,399,2999,rev);
 exception when serialization_failure then rejected:=true; end;
 assert rejected,'stale save blocked';
 assert not has_function_privilege('anon','public.qa_subscription_action(text)','execute');
 assert not has_function_privilege('authenticated','public.due_subscription_receipts()','execute');
end $$;
rollback;
