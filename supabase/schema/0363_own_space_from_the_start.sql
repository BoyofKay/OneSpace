-- 0363 (D227, owner 24 Dec 2026): the app opens ready to use.
--  * A new person gets their own space the first time the app opens.
--  * It happens once per account. After leaving, being removed or deleting a
--    space, the person still chooses: join, invite or create (21 Nov decision).
--  * Someone alone in their own space can accept an invitation. Their own space
--    closes and they join the partner's. Private records live in the personal
--    space (0243), so they are not touched.
-- Installed app versions never call open_my_space and do not offer Accept while
-- a space exists, so nothing changes for them.

alter table public.user_private_spaces
  add column if not exists first_space_at timestamptz;
comment on column public.user_private_spaces.first_space_at is
  'When this account first belonged to a space it can invite a partner to. Set once; open_my_space acts only while it is null.';

-- Anyone who has, or is known to have had, a space keeps today's behaviour.
update public.user_private_spaces p set first_space_at=now()
where p.first_space_at is null and (
  exists(select 1 from public.space_members m where m.user_id=p.owner_id)
  or exists(select 1 from public.spaces s
            where s.created_by=p.owner_id and s.personal_owner is null)
  or exists(select 1 from public.space_invitations i where i.accepted_by=p.owner_id)
  or exists(select 1 from public.account_notices n where n.user_id=p.owner_id
            and n.kind in ('partner_left','you_left','partner_removed_you',
              'you_removed_partner','space_deleted','you_deleted_space',
              'partner_deleted_account')));

create or replace function private.remember_first_space()
returns trigger language plpgsql security definer set search_path=''
as $fn$
begin
  update public.user_private_spaces set first_space_at=now()
  where owner_id=new.user_id and first_space_at is null;
  return null;
end $fn$;
revoke all on function private.remember_first_space() from public,anon,authenticated;
drop trigger if exists remember_first_space on public.space_members;
create trigger remember_first_space after insert on public.space_members
for each row execute function private.remember_first_space();

create or replace function private.open_my_space()
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare
  me uuid:=auth.uid();
  mine public.user_private_spaces%rowtype;
  current_space uuid;
begin
  if me is null then raise exception 'Sign in required' using errcode='28000'; end if;
  -- Two phones opening together wait here, so only one space is made.
  select * into mine from public.user_private_spaces where owner_id=me for update;
  if not found then return jsonb_build_object('space_id',null,'opened',false); end if;
  current_space:=private.couple_space_id(me);
  if current_space is not null then
    return jsonb_build_object('space_id',current_space,'opened',false);
  end if;
  if mine.first_space_at is not null or private.qa_account_pending_delete(me) then
    return jsonb_build_object('space_id',null,'opened',false);
  end if;
  return jsonb_build_object('space_id',private.create_space(),'opened',true);
end $fn$;
revoke all on function private.open_my_space() from public,anon;
grant execute on function private.open_my_space() to authenticated;

create or replace function public.open_my_space()
returns jsonb language sql set search_path=''
as $fn$ select private.open_my_space() $fn$;
revoke all on function public.open_my_space() from public,anon;
grant execute on function public.open_my_space() to authenticated;

-- The space this person created and is alone in, or null.
create or replace function private.own_solo_space(p_user uuid)
returns uuid language sql stable security definer set search_path=''
as $fn$
  select s.id from public.space_members m
  join public.spaces s on s.id=m.space_id
  where m.user_id=p_user and s.created_by=p_user and s.personal_owner is null
    and not exists(select 1 from public.space_members o
                   where o.space_id=s.id and o.user_id<>p_user)
    -- More than one membership is never replaced automatically.
    and (select count(*) from public.space_members a where a.user_id=p_user)=1
$fn$;
revoke all on function private.own_solo_space(uuid) from public,anon,authenticated;

-- Closes the caller's own solo space so they can join a partner. Refuses if it
-- still holds any record: content is never deleted by accepting an invitation. The
-- list comes from the live foreign keys, so a table added later is covered.
create or replace function private.close_solo_space_for_joining(p_space uuid)
returns void language plpgsql security definer set search_path=''
as $fn$
declare r record; found_one boolean; t text; me uuid:=auth.uid();
begin
  -- Alone, "shared" means nobody else: such records (from older app
  -- versions) go to the person's private space, as 0243 does.
  foreach t in array array['activities','daily_checkins','goals','items_to_sort',
    'memories','occasion_plans','places','saved_contacts','shared_trips',
    'space_counters'] loop
    execute format('update public.%I set visibility=''private'', space_id=$1 '
      'where space_id=$2 and created_by=$3',t)
      using private.ensure_personal_space(me),p_space,me;
  end loop;
  for r in
    select c.conrelid::regclass as tbl, a.attname as col
    from pg_catalog.pg_constraint c
    join pg_catalog.pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
    join pg_catalog.pg_class t on t.oid=c.conrelid
    where c.contype='f' and c.confrelid='public.spaces'::regclass
      and t.relnamespace='public'::regnamespace
      -- Settings and traces of the space itself, not something a person wrote.
      and t.relname not in ('space_members','space_invitations',
        'space_holiday_sources','space_notifications','record_action_history',
        'qa_archive_job_progress')
  loop
    execute format('select exists(select 1 from %s where %I=$1)',r.tbl,r.col)
      into found_one using p_space;
    if found_one then
      raise exception 'Your space still has items in it. Delete your space in My Space first, then accept the invitation.';
    end if;
  end loop;
  delete from public.spaces where id=p_space;
end $fn$;
revoke all on function private.close_solo_space_for_joining(uuid) from public,anon,authenticated;

create or replace function private.accept_invitation(p_token text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
 me uuid := auth.uid();
 inv public.space_invitations%rowtype;
 verified_email text;
 own uuid;
begin
 if me is null then raise exception 'Sign in required'; end if;
 select lower(email) into verified_email from auth.users
 where id=me and email_confirmed_at is not null;
 if verified_email is null then
   raise exception 'Verify your account email before joining'; end if;
 own:=private.own_solo_space(me);
 if own is null and exists(select 1 from public.space_members where user_id=me) then
   raise exception 'You already belong to a space'; end if;
 select * into inv from public.space_invitations
 where token=lower(btrim(p_token));
 if not found then raise exception 'Invitation is invalid or expired'; end if;
 if inv.invited_by=me then raise exception 'You cannot join your own invitation'; end if;
 -- Parent then child locks are consistent with issuing/replacing. Both spaces
 -- are locked in one order, so two people accepting each other cannot deadlock.
 perform 1 from public.spaces where id in (inv.space_id,own) order by id for update;
 select * into inv from public.space_invitations where id=inv.id for update;
 if not found or inv.accepted_at is not null or inv.revoked_at is not null
     or inv.expires_at<=now() then
   raise exception 'Invitation is invalid or expired'; end if;
 if inv.invited_email is null or inv.invited_email<>verified_email then
   raise exception 'This invitation is for a different verified email'; end if;
 if (select count(*) from public.space_members where space_id=inv.space_id)>=2 then
   raise exception 'This space is already full'; end if;
 if own is not null then
   -- Somebody may have joined it while we waited for the lock.
   if private.own_solo_space(me) is distinct from own then
     raise exception 'You already belong to a space'; end if;
   perform private.close_solo_space_for_joining(own);
 end if;
 insert into public.space_members(space_id,user_id) values(inv.space_id,me);
 update public.space_invitations set accepted_by=me,
   accepted_at=now(),delivery_status='accepted' where id=inv.id;
 update public.space_invitations set revoked_at=now(),delivery_status='revoked'
 where space_id=inv.space_id and id<>inv.id
   and accepted_at is null and revoked_at is null;
 return inv.space_id;
end $$;

-- As 0158, except that being alone in one's own space no longer counts as paired.
create or replace function private.resolve_my_addressed_invitation(p_token text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
  me uuid:=auth.uid();
  verified_email text;
  old_inv public.space_invitations%rowtype;
  valid_inv public.space_invitations%rowtype;
begin
  if me is null then raise exception 'Sign in required' using errcode='28000'; end if;
  select lower(trim(email)) into verified_email from auth.users
    where id=me and email_confirmed_at is not null;
  if verified_email is null then return jsonb_build_object('status','confirm_email'); end if;
  if p_token is null or p_token !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object('status','invalid'); end if;
  select * into old_inv from public.space_invitations
    where token=lower(p_token) limit 1;
  if not found then return jsonb_build_object('status','invalid'); end if;
  if old_inv.invited_email is distinct from verified_email then
    return jsonb_build_object('status','wrong_account'); end if;
  if exists(select 1 from public.space_members
      where user_id=me and space_id=old_inv.space_id) then
    return jsonb_build_object('status','already_joined'); end if;
  if private.own_solo_space(me) is null
     and exists(select 1 from public.space_members where user_id=me) then
    return jsonb_build_object('status','already_paired'); end if;
  if old_inv.accepted_at is null and old_inv.revoked_at is null
      and old_inv.expires_at>now() then
    valid_inv:=old_inv;
  else
    select * into valid_inv from public.space_invitations i
      where i.space_id=old_inv.space_id and i.invited_email=verified_email
        and i.accepted_at is null and i.revoked_at is null and i.expires_at>now()
      order by i.created_at desc limit 1;
    if not found then
      return jsonb_build_object('status',
         case when old_inv.accepted_at is not null then 'already_used'
              when old_inv.expires_at<=now() then 'expired' else 'replaced' end);
    end if;
  end if;
  if (select count(*) from public.space_members where space_id=valid_inv.space_id)>=2 then
    return jsonb_build_object('status','full'); end if;
  return jsonb_build_object(
    'status',case when valid_inv.id=old_inv.id then 'ready' else 'updated' end,
    'code',valid_inv.token
  );
end $$;

-- As 0215, except that being alone in one's own space no longer counts as paired.
create or replace function private.qa_find_my_addressed_invitation()
returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare
  me uuid:=auth.uid();
  confirmed_email text;
  candidate public.space_invitations%rowtype;
begin
  if me is null then raise exception 'Sign in required' using errcode='28000';end if;
  select lower(btrim(u.email)) into confirmed_email
  from auth.users u where u.id=me and u.email_confirmed_at is not null;
  if confirmed_email is null
  then return jsonb_build_object('status','confirm_email');end if;
  if private.own_solo_space(me) is null
     and exists(select 1 from public.space_members sm where sm.user_id=me)
  then return jsonb_build_object('status','already_paired');end if;
  select i.* into candidate
  from public.space_invitations i
  where lower(btrim(i.invited_email))=confirmed_email
    and i.invited_by<>me
    and i.accepted_at is null and i.revoked_at is null
    and i.expires_at>now()
    and exists(select 1 from public.space_members owner_member
      where owner_member.space_id=i.space_id
        and owner_member.user_id=i.invited_by)
    and (select count(*) from public.space_members current_members
         where current_members.space_id=i.space_id)<2
  order by i.created_at desc limit 1;
  if not found then return jsonb_build_object('status','none');end if;
  return jsonb_build_object('status','ready',
    'code',candidate.token,
    'expires_at',candidate.expires_at);
end $fn$;

