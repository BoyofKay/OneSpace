-- Checks for 0363 with throwaway accounts. The block always ends with an error,
-- so everything it did is undone: "ALL PASSED" is the success message.
do $t$
declare
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); d uuid:=gen_random_uuid();
  tag text:=substr(replace(gen_random_uuid()::text,'-',''),1,10);
  ma text:='os-a-'||tag||'@example.invalid'; mb text:='os-b-'||tag||'@example.invalid';
  mc text:='os-c-'||tag||'@example.invalid'; md text:='os-d-'||tag||'@example.invalid';
  pa uuid; pb uuid; pc uuid; s uuid; s2 uuid; x uuid; r jsonb; n bigint; t record; n_id uuid;
  ta text; tb text; tc text; td text; before text; after text; was_exp timestamptz;
begin
  insert into auth.users(instance_id,id,aud,role,email,email_confirmed_at,created_at,updated_at,raw_user_meta_data,raw_app_meta_data)
  select '00000000-0000-0000-0000-000000000000',u.id,'authenticated','authenticated',u.mail,now(),now(),now(),jsonb_build_object('display_name',u.nm),'{}'
  from (values(a,ma,'Ann'),(b,mb,'Bob'),(c,mc,'Cat'),(d,md,'Dan')) u(id,mail,nm);
  create temp table os_fp(who uuid, tbl text, fp text) on commit drop;
  create function pg_temp.os_print(p uuid[]) returns text language plpgsql as $f$
  declare q record; one text; total text:='';
  begin
    for q in select table_name from information_schema.columns where table_schema='public'
      and column_name='private_space_id' order by 1 loop
      execute format('select coalesce(md5(string_agg(to_jsonb(z)::text,''|'' order by to_jsonb(z)::text)),''-'') from public.%I z where private_space_id=any($1)',q.table_name) into one using p;
      total:=total||q.table_name||':'||one||' ';
    end loop;
    return total;
  end $f$;

  -- 1. A new account: private space, no shared one, app usable at once.
  perform set_config('request.jwt.claim.sub',a::text,true); set local role authenticated;
  if public.onespace_today(current_date) is not null then raise exception 'FAIL 1a older app must still see null'; end if;
  r:=public.onespace_my_today(current_date);
  if r->>'is_private_space'<>'true' or (r->>'member_count')::int<>1 or jsonb_array_length(r->'members')<>1
     or r->'members'->0->>'is_me'<>'true' then raise exception 'FAIL 1b %',r; end if;
  pa:=(r->>'space_id')::uuid;
  insert into public.notes(private_space_id,created_by,title,visibility) values(a,a,'A secret note','private');
  insert into public.tasks(private_space_id,created_by,title,visibility,target_date) values(a,a,'A secret task','private',current_date);
  insert into public.daily_checkins(private_space_id,created_by,checkin_date,mood,message,gratitude,visibility) values(a,a,current_date,4,'A secret','','private');
  insert into public.space_special_dates(space_id,kind,month,day,year) values(pa,'anniversary',5,6,2020);
  insert into public.space_special_dates(space_id,kind,title,month,day) values(pa,'custom','A secret day',7,8);
  insert into public.space_holiday_sources(space_id,country_code) values(pa,'EG');
  if jsonb_array_length(public.onespace_my_today(current_date)->'attention')<1 then raise exception 'FAIL 1c task not on Today'; end if;
  insert into public.items_to_sort(private_space_id,created_by,title,visibility) values(a,a,'A link','private');
  insert into public.shared_trips(private_space_id,created_by,title,visibility) values(a,a,'A quiet trip','private');
  if (public.onespace_my_today(current_date)->'badges'->>'items_to_sort')::int<>1 then raise exception 'FAIL 1f'; end if;
  if not exists(select 1 from public.search_everything('quiet','All',pa)) then raise exception 'FAIL 1g'; end if;
  begin insert into public.space_members(space_id,user_id) values(pa,a); raise exception 'FAIL 1d';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  -- Still no shared item while alone.
  begin insert into public.daily_checkins(space_id,created_by,checkin_date,mood,message,gratitude,visibility) values(pa,a,current_date-1,4,'x','','shared');
    if exists(select 1 from public.daily_checkins where created_by=a and visibility='shared') then raise exception 'FAIL 1e'; end if;
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;

  -- 2. A invites B and B invites A, neither has a shared space. B also invites C, C invites B, D invites A.
  ta:=public.create_addressed_invitation(pa,mb,false);
  if ta<>public.create_addressed_invitation(pa,mb,false) then raise exception 'FAIL 2a resend'; end if;
  begin perform public.create_addressed_invitation(pa,mc,false); raise exception 'FAIL 2b second without confirm';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  if public.onespace_my_today(current_date)->>'pending_invitation_expires_at' is null then raise exception 'FAIL 2c'; end if;
  if not exists(select 1 from public.space_invitations where token=ta and expires_at between now()+interval '47 hours' and now()+interval '49 hours') then raise exception 'FAIL 2d'; end if;
  if exists(select 1 from public.space_members where user_id=a) then raise exception 'FAIL 2e space made on sending'; end if;
  perform set_config('request.jwt.claim.sub',b::text,true);
  pb:=(public.onespace_my_today(current_date)->>'space_id')::uuid;
  insert into public.notes(private_space_id,created_by,title,visibility) values(b,b,'B secret note','private');
  insert into public.space_special_dates(space_id,kind,title,month,day) values(pb,'custom','B secret day',1,2);
  tb:=public.create_addressed_invitation(pb,ma,false);
  if public.qa_find_my_addressed_invitation()->>'code'<>ta then raise exception 'FAIL 2f'; end if;
  -- Nobody can invite from someone else's space.
  begin perform public.create_addressed_invitation(pa,mc,true); raise exception 'FAIL 2g';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',c::text,true);
  pc:=(public.onespace_my_today(current_date)->>'space_id')::uuid;
  tc:=public.create_addressed_invitation(pc,mb,false);
  begin perform public.accept_invitation(ta); raise exception 'FAIL 2h wrong person';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  if public.resolve_my_addressed_invitation(ta)->>'status'<>'wrong_account' then raise exception 'FAIL 2i'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  begin perform public.accept_invitation(ta); raise exception 'FAIL 2j own';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;

  -- 3. B accepts A's: one shared space, both in it, other sent ones closed, private data unchanged.
  reset role; before:=pg_temp.os_print(array[a,b]); set local role authenticated;
  perform set_config('request.jwt.claim.sub',b::text,true);
  s:=public.accept_invitation(ta);
  reset role;
  if (select array_agg(user_id order by user_id) from public.space_members where space_id=s)
     is distinct from (select array_agg(u order by u) from unnest(array[a,b]) u) then raise exception 'FAIL 3a'; end if;
  if s in (pa,pb) or (select personal_owner from public.spaces where id=s) is not null then raise exception 'FAIL 3b'; end if;
  if exists(select 1 from public.space_invitations where invited_by in (a,b) and accepted_at is null and revoked_at is null) then raise exception 'FAIL 3c'; end if;
  if (select revoked_at from public.space_invitations where token=tb) is null then raise exception 'FAIL 3d'; end if;
  after:=pg_temp.os_print(array[a,b]); if before<>after then raise exception 'FAIL 3e private rows changed'; end if;
  if not exists(select 1 from public.space_notifications where recipient_id=a and kind='joined') then raise exception 'FAIL 3f A not told'; end if;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',a::text,true);
  begin perform public.accept_invitation(tb); raise exception 'FAIL 3g closed invite usable';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  if public.onespace_my_today(current_date)->>'space_id'<>s::text or public.onespace_today(current_date)->>'space_id'<>s::text
     or public.onespace_my_today(current_date)->>'is_private_space'<>'false' then raise exception 'FAIL 3h'; end if;
  begin perform public.create_addressed_invitation(pa,mc,true); raise exception 'FAIL 3i invite while paired';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  -- C's invitation to B can't be used while B is paired.
  perform set_config('request.jwt.claim.sub',b::text,true);
  if public.qa_find_my_addressed_invitation()->>'status'<>'already_paired' then raise exception 'FAIL 3j'; end if;
  begin perform public.accept_invitation(tc); raise exception 'FAIL 3k';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;

  -- 4. Privacy: B sees nothing private of A, in any table; the same for C as a stranger.
  foreach x in array array[b,c] loop
    perform set_config('request.jwt.claim.sub',x::text,true);
    for t in select k.table_name,k.column_name from information_schema.columns k join information_schema.tables z using(table_schema,table_name)
      where k.table_schema='public' and z.table_type='BASE TABLE' and k.column_name in ('private_space_id','space_id') loop
      begin
        execute format('select count(*) from public.%I where %I = any($1)',t.table_name,t.column_name) into n
          using case t.column_name when 'space_id' then array[pa] else array[a] end;
      exception when insufficient_privilege then n:=0; end;
      if n<>0 then raise exception 'FAIL 4 % can read %.% (%)',case when x=b then 'partner' else 'stranger' end,t.table_name,t.column_name,n; end if;
    end loop;
    if exists(select 1 from public.spaces where id=pa) or exists(select 1 from public.search_everything('quiet','All',pa)) then raise exception 'FAIL 4b'; end if;
    update public.space_special_dates set title='stolen' where space_id=pa; get diagnostics n=row_count;
    if n<>0 then raise exception 'FAIL 4c'; end if;
    begin insert into public.space_special_dates(space_id,kind,title,month,day) values(pa,'custom','in',1,1); raise exception 'FAIL 4d';
    exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  end loop;
  if public.onespace_my_today(current_date)->>'space_id'<>pc::text then raise exception 'FAIL 4e'; end if;

  -- 5. A chooses to share their anniversary; B sees it but can't take it away.
  perform set_config('request.jwt.claim.sub',a::text,true);
  update public.space_special_dates set space_id=s where space_id=pa and kind='anniversary';
  insert into public.tasks(space_id,created_by,title,visibility) values(s,a,'shared task','shared');
  perform set_config('request.jwt.claim.sub',b::text,true);
  if (select count(*) from public.space_special_dates where space_id=s)<>1 then raise exception 'FAIL 5a'; end if;
  begin update public.space_special_dates set space_id=pb where space_id=s; raise exception 'FAIL 5b';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;

  -- 6. A made the invitation and A leaves: ends for both, private kept, both told, nobody gets a new space.
  perform set_config('request.jwt.claim.sub',c::text,true);
  begin perform public.qa_end_current_relationship(s,'leave_space','DELETE SHARED CONTENT'); raise exception 'FAIL 6a stranger';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',a::text,true);
  if public.my_space_lifecycle_status()->>'can_leave'<>'true' then raise exception 'FAIL 6b'; end if;
  reset role; before:=pg_temp.os_print(array[a,b]); set local role authenticated;
  perform public.qa_end_current_relationship(s,'leave_space','DELETE SHARED CONTENT');
  reset role;
  after:=pg_temp.os_print(array[a,b]); if before<>after then raise exception 'FAIL 6c'; end if;
  if exists(select 1 from public.spaces where id=s) or exists(select 1 from public.space_members where user_id in (a,b))
     or exists(select 1 from public.spaces where created_by in (a,b) and personal_owner is null) then raise exception 'FAIL 6d'; end if;
  if exists(select 1 from public.tasks where title='shared task' and created_by=a) then raise exception 'FAIL 6e'; end if;
  if (select kind from public.account_notices where user_id=a)<>'you_left' or (select kind from public.account_notices where user_id=b)<>'partner_left'
    or (select title from public.account_notices where user_id=b)<>'Ann left your shared space' then raise exception 'FAIL 6f'; end if;
  if (select count(*) from public.space_special_dates where space_id=pa)<>1 or (select count(*) from public.space_special_dates where space_id=pb)<>1 then raise exception 'FAIL 6g'; end if;
  set local role authenticated;
  if public.onespace_my_today(current_date)->>'space_id'<>pa::text or public.onespace_today(current_date) is not null then raise exception 'FAIL 6h'; end if;

  -- 7. They pair again; this time the invited person (A) leaves.
  perform set_config('request.jwt.claim.sub',b::text,true);
  tb:=public.create_addressed_invitation(pb,ma,false);
  perform set_config('request.jwt.claim.sub',a::text,true);
  s:=public.accept_invitation(tb);
  perform public.qa_end_current_relationship(s,'leave_space','DELETE SHARED CONTENT');
  reset role;
  if exists(select 1 from public.space_members where user_id in (a,b)) then raise exception 'FAIL 7'; end if;
  set local role authenticated;

  -- 8. Older app: D makes a shared space, adds a date, invites A; A (new app) accepts into it.
  perform set_config('request.jwt.claim.sub',d::text,true);
  s2:=public.create_space();
  td:=public.create_addressed_invitation(s2,ma,false);
  if public.onespace_today(current_date)->>'space_id'<>s2::text then raise exception 'FAIL 8a'; end if;
  perform set_config('request.jwt.claim.sub',a::text,true);
  if public.accept_invitation(td)<>s2 then raise exception 'FAIL 8b older sender keeps their space'; end if;
  -- Older app actions still work: the sender removes, the other can't.
  begin perform public.qa_end_current_relationship(s2,'remove_partner','DELETE SHARED CONTENT'); raise exception 'FAIL 8c';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',d::text,true);
  perform public.qa_end_current_relationship(s2,'remove_partner','DELETE SHARED CONTENT');
  s2:=public.create_space();
  perform public.qa_end_current_relationship(s2,'delete_space','DELETE SHARED CONTENT');

  -- 9. D alone in a shared space with dates, a country, older "shared" rows and an open invitation: moved quietly.
  s2:=public.create_space();
  insert into public.space_special_dates(space_id,kind,month,day) values(s2,'anniversary',3,4);
  insert into public.space_special_dates(space_id,kind,person_id,month,day) values(s2,'birthday',d,3,4);
  insert into public.space_holiday_sources(space_id,country_code) values(s2,'SA');
  td:=public.create_addressed_invitation(s2,mc,false);
  reset role;
  perform set_config('request.jwt.claim.sub','',true);
  insert into public.items_to_sort(space_id,created_by,title,visibility) values(s2,d,'older link','shared');
  insert into public.notes(space_id,created_by,title,visibility) values(s2,d,'older note','shared');
  select expires_at into was_exp from public.space_invitations where token=td;
  perform set_config('request.jwt.claim.sub',d::text,true); set local role authenticated;
  if not public.leave_empty_space() then raise exception 'FAIL 9a'; end if;
  if public.leave_empty_space() then raise exception 'FAIL 9b twice'; end if;
  x:=(public.onespace_my_today(current_date)->>'space_id')::uuid;
  reset role;
  if exists(select 1 from public.spaces where id=s2) or exists(select 1 from public.space_members where user_id=d) then raise exception 'FAIL 9c'; end if;
  if (select count(*) from public.space_special_dates where space_id=x)<>2 or not exists(select 1 from public.space_holiday_sources where space_id=x and country_code='SA')
     or not exists(select 1 from public.items_to_sort where private_space_id=d and visibility='private')
     or not exists(select 1 from public.notes where private_space_id=d and title='older note') then raise exception 'FAIL 9d lost something'; end if;
  if not exists(select 1 from public.space_invitations where token=td and space_id=x and expires_at=was_exp and revoked_at is null) then raise exception 'FAIL 9e'; end if;
  if exists(select 1 from public.account_notices where user_id=d and created_at>=now() and kind='you_deleted_space') then raise exception 'FAIL 9f'; end if;

  -- 10. Something that can't be moved keeps the space open, and changes nothing.
  perform set_config('request.jwt.claim.sub',d::text,true); set local role authenticated;
  perform public.create_space();
  reset role;
  select m.space_id into s2 from public.space_members m where m.user_id=d;
  perform set_config('request.jwt.claim.sub','',true);
  insert into public.space_special_dates(space_id,kind,title,month,day,created_by) values(s2,'custom','someone else''s',1,1,c);
  insert into public.space_special_dates(space_id,kind,title,month,day,created_by) values(s2,'custom','mine',1,1,d);
  perform set_config('request.jwt.claim.sub',d::text,true); set local role authenticated;
  if public.leave_empty_space() then raise exception 'FAIL 10a'; end if;
  reset role;
  if (select count(*) from public.space_special_dates where space_id=s2)<>2 then raise exception 'FAIL 10b half moved'; end if;
  delete from public.space_special_dates where space_id=s2 and created_by=c;
  -- A photo of an older shared note can't follow the note: also left as it is.
  insert into public.notes(space_id,created_by,title,visibility) values(s2,d,'with photo','shared') returning id into n_id;
  insert into public.note_images(note_id,created_by,object_path) values(n_id,d,n_id||'/'||d||'/'||gen_random_uuid()||'.jpg');
  perform set_config('request.jwt.claim.sub',d::text,true); set local role authenticated;
  if public.leave_empty_space() then raise exception 'FAIL 10c'; end if;
  reset role;
  if not exists(select 1 from public.notes where id=n_id and space_id=s2) then raise exception 'FAIL 10d'; end if;
  perform set_config('request.jwt.claim.sub','',true);
  delete from public.notes where id=n_id;
  -- D already has a private anniversary from step 9: a second one is kept too.
  insert into public.space_special_dates(space_id,kind,month,day,created_by) values(s2,'anniversary',5,6,d);

  -- 11. The invited person is alone in an older shared space: it closes when they accept C's invitation.
  perform set_config('request.jwt.claim.sub',c::text,true); set local role authenticated;
  tc:=public.create_addressed_invitation(pc,md,true);
  perform set_config('request.jwt.claim.sub',d::text,true);
  if public.qa_find_my_addressed_invitation()->>'status'<>'ready' or public.resolve_my_addressed_invitation(tc)->>'status'<>'ready' then raise exception 'FAIL 11a'; end if;
  s:=public.accept_invitation(tc);
  reset role;
  if s=s2 or exists(select 1 from public.spaces where id=s2) or not exists(select 1 from public.space_special_dates where space_id=x and title='mine') then raise exception 'FAIL 11b'; end if;
  if not exists(select 1 from public.space_special_dates where space_id=x and kind='custom' and title='Our anniversary' and (month,day)=(5,6))
     or not exists(select 1 from public.space_special_dates where space_id=x and kind='anniversary' and (month,day)=(3,4)) then raise exception 'FAIL 11c'; end if;
  -- A partner may edit a shared date, but not take it over or away.
  perform set_config('request.jwt.claim.sub',c::text,true); set local role authenticated;
  insert into public.space_special_dates(space_id,kind,title,month,day) values(s,'custom','ours',2,2) returning id into n_id;
  perform set_config('request.jwt.claim.sub',d::text,true);
  update public.space_special_dates set day=3 where id=n_id;
  begin update public.space_special_dates set created_by=d where id=n_id; raise exception 'FAIL 11d';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  begin update public.space_special_dates set space_id=x where id=n_id; raise exception 'FAIL 11e';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  reset role;
  if not exists(select 1 from public.space_special_dates where id=n_id and space_id=s and day=3 and created_by=c) then raise exception 'FAIL 11f'; end if;

  -- 12. Account deletion. C asks to delete: no inviting or accepting, then on the day it ends for both.
  insert into public.account_deletion_requests(user_id,purge_after) values(a,now()+interval '7 days');
  perform set_config('request.jwt.claim.sub',a::text,true); set local role authenticated;
  begin perform public.create_addressed_invitation(pa,mb,true); raise exception 'FAIL 12a';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  perform set_config('request.jwt.claim.sub',b::text,true);
  tb:=public.create_addressed_invitation(pb,ma,true);
  perform set_config('request.jwt.claim.sub',a::text,true);
  begin perform public.accept_invitation(tb); raise exception 'FAIL 12b';
  exception when others then if sqlerrm like 'FAIL%' then raise; end if; end;
  reset role;
  if exists(select 1 from public.space_members where user_id in (a,b)) then raise exception 'FAIL 12c'; end if;
  insert into public.account_deletion_requests(user_id,purge_after) values(c,now()-interval '1 minute');
  before:=pg_temp.os_print(array[c,d]);
  delete from public.account_notices where user_id in (c,d);
  set local role service_role;
  r:=public.qa_due_account_close_current_relationship(c);
  reset role;
  after:=pg_temp.os_print(array[c,d]); if before<>after then raise exception 'FAIL 12d'; end if;
  if exists(select 1 from public.spaces where id=s) or exists(select 1 from public.spaces where created_by=d and personal_owner is null)
     or (select kind from public.account_notices where user_id=d)<>'partner_deleted_account' then raise exception 'FAIL 12e'; end if;
  perform set_config('request.jwt.claim.sub',d::text,true); set local role authenticated;
  if public.onespace_my_today(current_date)->>'space_id'<>x::text then raise exception 'FAIL 12f survivor'; end if;
  reset role; set local role service_role;
  r:=public.qa_retire_due_account_legacy_solo(c);
  reset role;
  if exists(select 1 from public.spaces where created_by=c) then raise exception 'FAIL 12g'; end if;

  raise exception 'ALL PASSED (everything undone)';
end $t$;
