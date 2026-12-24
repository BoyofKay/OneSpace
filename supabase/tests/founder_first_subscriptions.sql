-- QA only. Rollback-only. Proves the Founder-first start (0356).
begin;
do $$
declare
 founder uuid; other uuid; ends timestamptz; j jsonb; born timestamptz;
begin
 perform 1 from private.subscription_rollout where qa;
 assert found, 'QA only';
 delete from private.subscription_simulations;
 select u.id,u.created_at into strict founder,born from auth.users u
  join private.app_founders f on f.user_id=u.id limit 1;
 select u.id into strict other from auth.users u
  where not exists(select 1 from private.app_founders f where f.user_id=u.id)
  and not coalesce(private.is_website_founder(u.email),false) and u.deleted_at is null limit 1;

 -- Installed, nothing started: the same as today for everybody.
 update private.subscription_rollout set rollout_at=null,founders_at=null;
 assert private.subscription_status(founder)=jsonb_build_object('state','disabled','can_create',true),'idle Founder';
 assert private.subscription_status(other)=jsonb_build_object('state','disabled','can_create',true),'idle other';

 -- A future Founder start does nothing yet.
 update private.subscription_rollout set founders_at=now()+interval '1 day';
 assert private.subscription_status(founder)->>'state'='disabled','future start';

 -- Founders only. Year counts from the start, or from a later registration.
 update private.subscription_rollout set founders_at=now()-interval '10 days';
 j:=private.subscription_status(founder); ends:=(j->>'ends_at')::timestamptz;
 assert j->>'state'='founder' and (j->>'can_create')::boolean,'Founder year';
 assert (j->>'starts_at')::timestamptz=greatest(born,now()-interval '10 days'),'Founder anchor';
 assert ends=(j->>'starts_at')::timestamptz+interval '1 year','calendar year';
 assert private.subscription_status(other)=jsonb_build_object('state','disabled','can_create',true),'others untouched';
 update auth.users set created_at=now()-interval '1 day' where id=founder;
 assert (private.subscription_status(founder)->>'starts_at')::timestamptz=now()-interval '1 day','later registration';
 update auth.users set created_at=born where id=founder;

 -- Signed-in calls: others can create, no stores yet for either.
 perform set_config('request.jwt.claim.sub',other::text,true);
 insert into public.notes(created_by,private_space_id,title,visibility) values(other,other,'Founder first','private');
 assert public.my_subscription()->>'state'='disabled','other sees no screen';
 perform set_config('request.jwt.claim.sub',founder::text,true);
 insert into public.notes(created_by,private_space_id,title,visibility) values(founder,founder,'Founder first','private');
 assert public.my_subscription()->>'state'='founder','Founder sees screen';

 -- The general rollout starts trials now and leaves the Founder year alone.
 update private.subscription_rollout set rollout_at=now();
 assert (private.subscription_status(founder)->>'ends_at')::timestamptz=ends,'Founder year not moved';
 j:=private.own_subscription(other);
 assert j->>'state'='trial' and (j->>'starts_at')::timestamptz=now(),'trial from general start';

 -- Without a Founder start, everything keeps the earlier single-date rule.
 update private.subscription_rollout set founders_at=null,rollout_at=now()-interval '2 days';
 assert (private.subscription_status(founder)->>'starts_at')::timestamptz=greatest(born,now()-interval '2 days'),'single date';

 -- A finished Founder year never locks anyone while others have open access.
 update auth.users set created_at=now()-interval '3 years' where id=founder;
 update private.subscription_rollout set founders_at=now()-interval '2 years',rollout_at=null;
 assert private.subscription_status(founder)=jsonb_build_object('state','disabled','can_create',true),'no early lock';
 update private.subscription_rollout set rollout_at=now();
 assert private.own_subscription(founder)->>'state'='expired','expiry applies after general start';
end $$;
rollback;
