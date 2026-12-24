-- Rollback-only checks for 0363. Safe on QA: everything is undone at the end.
do $t$
declare
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  r jsonb; space_a uuid; space_b uuid; space_c uuid; personal_b uuid; tok text; tok2 text; msg text;
begin
  insert into auth.users(instance_id,id,aud,role,email,email_confirmed_at,created_at,updated_at,raw_user_meta_data,raw_app_meta_data)
  select '00000000-0000-0000-0000-000000000000',x.id,'authenticated','authenticated',x.mail,now(),now(),now(),'{}','{}'
  from (values(a,'own-space-a@example.invalid'),(b,'own-space-b@example.invalid'),(c,'own-space-c@example.invalid')) x(id,mail);

  -- 1. A new account has no space until the app asks, then exactly one.
  if exists(select 1 from public.space_members where user_id in (a,b,c)) then raise exception 'FAIL 1a'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  set local role authenticated;
  r:=public.open_my_space(); space_a:=(r->>'space_id')::uuid;
  if space_a is null or r->>'opened'<>'true' then raise exception 'FAIL 1b %',r; end if;
  r:=public.open_my_space();
  if (r->>'space_id')::uuid<>space_a or r->>'opened'<>'false' then raise exception 'FAIL 1c %',r; end if;
  if public.onespace_today(current_date)->>'space_id'<>space_a::text then raise exception 'FAIL 1d'; end if;

  -- 2. B opens too, adds things while alone, then A invites B.
  perform set_config('request.jwt.claim.sub',b::text,true);
  r:=public.open_my_space(); space_b:=(r->>'space_id')::uuid;
  -- The server refuses a shared check-in while alone; older rows may still exist.
  begin
    insert into public.daily_checkins(space_id,created_by,checkin_date,mood,message,gratitude,visibility)
      values(space_b,b,current_date,4,'refused','','shared');
    raise exception 'FAIL 2 shared check-in while alone';
  exception when insufficient_privilege then null; end;
  reset role;
  insert into public.daily_checkins(space_id,created_by,checkin_date,mood,message,gratitude,visibility)
    values(space_b,b,current_date,4,'older check-in','','shared');
  insert into public.items_to_sort(space_id,created_by,title,visibility) values(space_b,b,'kept link','shared');
  if (select count(*) from public.daily_checkins where space_id=space_b)<>1
     or (select count(*) from public.items_to_sort where space_id=space_b)<>1 then raise exception 'FAIL 2 setup'; end if;
  set local role authenticated;
  insert into public.notes(private_space_id,created_by,title,visibility) values(b,b,'kept note','private');
  -- B also has an invitation out, to C.
  tok2:=public.create_addressed_invitation(space_b,'own-space-c@example.invalid',false);
  if public.qa_find_my_addressed_invitation()->>'status'<>'none' then raise exception 'FAIL 2a'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  tok:=public.create_addressed_invitation(space_a,'own-space-b@example.invalid',false);
  -- The inviter cannot use it, and somebody else cannot either.
  begin perform public.accept_invitation(tok); raise exception 'FAIL 2b';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',c::text,true);
  r:=public.open_my_space(); space_c:=(r->>'space_id')::uuid;
  begin perform public.accept_invitation(tok); raise exception 'FAIL 2c';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  if not exists(select 1 from public.space_members where user_id=c and space_id=space_c) then raise exception 'FAIL 2d'; end if;

  -- 3. B, alone in their own space, is offered the invitation and joins.
  perform set_config('request.jwt.claim.sub',b::text,true);
  if public.qa_find_my_addressed_invitation()->>'status'<>'ready' then raise exception 'FAIL 3a'; end if;
  if public.resolve_my_addressed_invitation(tok)->>'status'<>'ready' then raise exception 'FAIL 3b'; end if;
  if public.accept_invitation(tok)<>space_a then raise exception 'FAIL 3c'; end if;
  reset role;
  if exists(select 1 from public.spaces where id=space_b) then raise exception 'FAIL 3d own space still open'; end if;
  if (select count(*) from public.space_members where space_id=space_a)<>2
     or (select count(*) from public.space_members where user_id=b)<>1 then raise exception 'FAIL 3e'; end if;
  select id into personal_b from public.spaces where personal_owner=b;
  if not exists(select 1 from public.daily_checkins where created_by=b and visibility='private' and space_id=personal_b)
     or not exists(select 1 from public.items_to_sort where created_by=b and visibility='private' and space_id=personal_b)
     or not exists(select 1 from public.notes where created_by=b and private_space_id=b) then raise exception 'FAIL 3f records lost'; end if;
  if exists(select 1 from public.space_invitations where token=tok2) then raise exception 'FAIL 3g'; end if;
  -- A sees none of them.
  perform set_config('request.jwt.claim.sub',a::text,true);
  set local role authenticated;
  if exists(select 1 from public.daily_checkins where created_by=b)
     or exists(select 1 from public.items_to_sort where created_by=b)
     or exists(select 1 from public.notes where created_by=b) then raise exception 'FAIL 3h partner sees private records'; end if;

  -- 4. A paired person still cannot join a second space.
  perform set_config('request.jwt.claim.sub',c::text,true);
  tok2:=public.create_addressed_invitation(space_c,'own-space-b@example.invalid',false);
  perform set_config('request.jwt.claim.sub',b::text,true);
  if public.resolve_my_addressed_invitation(tok2)->>'status'<>'already_paired' then raise exception 'FAIL 4a'; end if;
  begin perform public.accept_invitation(tok2); raise exception 'FAIL 4b';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;

  -- 5. After leaving: no automatic space (21 Nov decision). The owner keeps one.
  perform public.qa_end_current_relationship(space_a,'leave_space','DELETE SHARED CONTENT');
  r:=public.open_my_space();
  if r->>'space_id' is not null then raise exception 'FAIL 5a %',r; end if;
  if public.create_space() is null then raise exception 'FAIL 5b'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  if public.open_my_space()->>'space_id' is null then raise exception 'FAIL 5c'; end if;

  -- 6. Deleting an own space while alone does not bring one back either.
  perform set_config('request.jwt.claim.sub',c::text,true);
  perform public.qa_end_current_relationship(space_c,'delete_space','DELETE SHARED CONTENT');
  if public.open_my_space()->>'space_id' is not null then raise exception 'FAIL 6'; end if;

  -- 7. A record that cannot be moved stops the join; nothing changes.
  perform set_config('request.jwt.claim.sub',a::text,true);
  select space_id into space_a from public.space_members where user_id=a;
  insert into public.space_special_dates(space_id,kind,title,month,day,created_by) values(space_a,'custom','Our day',5,1,a);
  perform set_config('request.jwt.claim.sub',b::text,true);
  select space_id into space_b from public.space_members where user_id=b;
  tok:=public.create_addressed_invitation(space_b,'own-space-a@example.invalid',false);
  perform set_config('request.jwt.claim.sub',a::text,true);
  begin perform public.accept_invitation(tok); raise exception 'FAIL 7a';
  exception when others then get stacked diagnostics msg=message_text; if msg not like 'Your space still has items%' then raise; end if; end;
  if not exists(select 1 from public.space_members where user_id=a and space_id=space_a)
     or not exists(select 1 from public.space_special_dates where space_id=space_a) then raise exception 'FAIL 7b'; end if;

  -- 8. Signed out: refused.
  reset role; set local role anon;
  begin perform public.open_my_space(); raise exception 'FAIL 8';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  reset role;
  raise exception 'own_space_ok';
exception when others then
  if sqlerrm<>'own_space_ok' then raise; end if;
end $t$;
select 'own space from the start: all checks passed' as result;
