-- 0363 (D230, owner 24 Dec 2026): the app works from each person's private space.
--  * Nobody needs a shared space to use the app.
--  * An invitation belongs to its sender. The shared space is created when the
--    invitation is accepted, with both people in it, and every other open
--    invitation of either person closes.
--  * Either partner can leave. The shared space and its content end for both, and
--    nobody gets a new empty shared space (replaces the 21 Nov 2026 rule).
--  * Special dates and holiday countries can be saved in the private space.
-- Installed app versions keep working: create_space, inviting from that space,
-- remove_partner and delete_space still behave as before, and onespace_today
-- still returns null for someone without a shared space.
-- Nothing here changes existing rows. Someone alone in a shared space moves to
-- their private space only when a new app version asks (leave_empty_space).

-- ------------------------------------------------------------ 1. locks & state

-- Everything that pairs or unpairs someone takes this lock first, in id order.
-- It is the same key qa_pending_account_pairing_guard uses.
create or replace function private.lock_people(p_a uuid, p_b uuid default null)
returns void language plpgsql set search_path='' as $fn$
declare u uuid;
begin
  for u in select distinct x from unnest(array[p_a,p_b]) x where x is not null order by x loop
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,5));
  end loop;
end $fn$;
revoke all on function private.lock_people(uuid,uuid) from public,anon,authenticated;

-- The shared space this person is alone in, or null.
create or replace function private.own_solo_space(p_user uuid)
returns uuid language sql stable security definer set search_path='' as $fn$
  select s.id from public.space_members m
  join public.spaces s on s.id=m.space_id
  where m.user_id=p_user and s.created_by=p_user and s.personal_owner is null
    and not exists(select 1 from public.space_members o
                   where o.space_id=s.id and o.user_id<>p_user)
$fn$;
revoke all on function private.own_solo_space(uuid) from public,anon,authenticated;

create or replace function private.is_paired(p_user uuid)
returns boolean language sql stable security definer set search_path='' as $fn$
  select exists(select 1 from public.space_members m
    join public.space_members o on o.space_id=m.space_id and o.user_id<>m.user_id
    where m.user_id=p_user)
$fn$;
revoke all on function private.is_paired(uuid) from public,anon,authenticated;

-- ------------------------------------------- 2. invitations without a space

-- An invitation may hang on the sender's own private space until it is accepted.
-- Members of a private space stay impossible.
create or replace function private.reject_personal_space_sharing()
returns trigger language plpgsql security definer set search_path='' as $fn$
declare owner_id uuid;
begin
  select s.personal_owner into owner_id from public.spaces s where s.id=new.space_id;
  if owner_id is null then return new; end if;
  if tg_table_name='space_invitations' then
    if new.invited_by=owner_id and new.accepted_at is null then return new; end if;
  end if;
  raise exception 'A personal space cannot be shared' using errcode='42501';
end $fn$;

create or replace function private.create_addressed_invitation(p_space_id uuid, p_email text, p_replace boolean default false)
returns text language plpgsql security definer set search_path='' as $fn$
declare
  me uuid := auth.uid();
  address text := lower(btrim(coalesce(p_email,'')));
  target uuid := p_space_id;
  active_inv public.space_invitations%rowtype;
  minted text;
begin
  if me is null then raise exception 'Sign in required'; end if;
  if length(address) not between 3 and 254 or
     address !~ '^[^[:space:]@<>]+@[^[:space:]@<>]+[.][^[:space:]@<>]+$' then
    raise exception 'Enter a valid partner email';
  end if;
  if exists(select 1 from auth.users where id=me and lower(email)=address) then
    raise exception 'You cannot invite yourself';
  end if;
  perform private.lock_people(me);
  if private.is_paired(me) then
    raise exception 'This space already has two partners'; end if;
  if target is null then target:=private.ensure_personal_space(me); end if;
  -- My private space, or (older app versions) a shared space I am alone in.
  perform 1 from public.spaces s where s.id=target and s.created_by=me
    and (s.personal_owner=me or s.id=private.own_solo_space(me)) for update;
  if not found then raise exception 'Only the space owner can invite a partner'; end if;
  select * into active_inv from public.space_invitations
    where invited_by=me and accepted_at is null and revoked_at is null
      and expires_at > now()
    order by created_at desc limit 1 for update;
  if found and not p_replace then
    if active_inv.invited_email=address and active_inv.space_id=target then
      return active_inv.token; -- Idempotent resend, original expiry.
    end if;
    raise exception 'An invitation is already active. Confirm replacement first';
  end if;
  update public.space_invitations
  set revoked_at=now(),delivery_status='revoked'
  where invited_by=me and accepted_at is null and revoked_at is null;
  minted := replace(gen_random_uuid()::text,'-','')||
            replace(gen_random_uuid()::text,'-','');
  insert into public.space_invitations
    (space_id,invited_by,invited_email,token,expires_at,delivery_status)
  values(target,me,address,minted,now()+interval '48 hours','pending');
  return minted;
end $fn$;

-- As 0158, except that being alone does not count as paired, and a newer
-- invitation from the same person is found wherever it was issued from.
create or replace function private.resolve_my_addressed_invitation(p_token text)
returns jsonb language plpgsql security definer set search_path='' as $fn$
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
  if private.is_paired(me) then
    return jsonb_build_object('status','already_paired'); end if;
  if old_inv.accepted_at is null and old_inv.revoked_at is null
      and old_inv.expires_at>now() then
    valid_inv:=old_inv;
  else
    select * into valid_inv from public.space_invitations i
      where i.invited_by=old_inv.invited_by and i.invited_email=verified_email
        and i.accepted_at is null and i.revoked_at is null and i.expires_at>now()
      order by i.created_at desc limit 1;
    if not found then
      return jsonb_build_object('status',
         case when old_inv.accepted_at is not null then 'already_used'
              when old_inv.expires_at<=now() then 'expired' else 'replaced' end);
    end if;
  end if;
  if private.is_paired(valid_inv.invited_by) then
    return jsonb_build_object('status','full'); end if;
  return jsonb_build_object(
    'status',case when valid_inv.id=old_inv.id then 'ready' else 'updated' end,
    'code',valid_inv.token);
end $fn$;

-- As 0215, with the same two changes.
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
  if private.is_paired(me)
  then return jsonb_build_object('status','already_paired');end if;
  select i.* into candidate
  from public.space_invitations i
  where lower(btrim(i.invited_email))=confirmed_email
    and i.invited_by<>me
    and i.accepted_at is null and i.revoked_at is null
    and i.expires_at>now()
    and not private.is_paired(i.invited_by)
    and not private.qa_account_pending_delete(i.invited_by)
  order by i.created_at desc limit 1;
  if not found then return jsonb_build_object('status','none');end if;
  return jsonb_build_object('status','ready',
    'code',candidate.token,
    'expires_at',candidate.expires_at);
end $fn$;

-- --------------------------------------- 3. closing an empty shared space

-- Moves what someone saved while alone in a shared space into their private
-- space, then closes the empty shared one. Returns false, with nothing changed,
-- if anything would be left behind: content is never deleted here. The list
-- comes from the live foreign keys, so a table added later is covered.
create or replace function private.close_solo_space(p_user uuid, p_space uuid)
returns boolean language plpgsql security definer set search_path='' as $fn$
declare r record; left_over boolean; personal uuid; person_col text;
begin
  personal:=private.ensure_personal_space(p_user);
  begin
    -- Files cannot be moved to another bucket from here, and an attachment left
    -- in the shared one would become unreadable.
    if exists(select 1 from public.note_images f join public.notes p on p.id=f.note_id where p.space_id=p_space)
       or exists(select 1 from public.memory_photos f join public.memories p on p.id=f.memory_id where p.space_id=p_space)
       or exists(select 1 from public.trip_attachments f join public.shared_trips p on p.id=f.trip_id where p.space_id=p_space)
       or exists(select 1 from public.items_to_sort i where i.space_id=p_space and i.file_path is not null)
       or exists(select 1 from public.activity_comments f join public.activities p on p.id=f.activity_id
           where p.space_id=p_space and f.voice_path is not null)
       or exists(select 1 from public.activity_components f join public.activities p on p.id=f.activity_id
           where p.space_id=p_space and f.kind in ('image','voice')) then
      raise exception 'attachments stay with their space' using errcode='OS363';
    end if;
    -- One anniversary per space: a second one is kept under its own title, and an
    -- identical one is not needed twice.
    update public.space_special_dates d set archived_at=now()
      from public.space_special_dates m
      where d.space_id=p_space and d.kind='anniversary' and d.archived_at is null
        and m.space_id=personal and m.kind='anniversary' and m.archived_at is null
        and (m.month,m.day)=(d.month,d.day) and (d.year is null or m.year is not distinct from d.year);
    update public.space_special_dates d set kind='custom',title='Our anniversary'
      where d.space_id=p_space and d.kind='anniversary' and d.archived_at is null
        and exists(select 1 from public.space_special_dates m
          where m.space_id=personal and m.kind='anniversary' and m.archived_at is null);
    update public.space_special_dates set space_id=personal
      where space_id=p_space and created_by=p_user;
    insert into public.space_holiday_sources(space_id,country_code,enabled,configured_by)
      select personal,h.country_code,h.enabled,p_user
      from public.space_holiday_sources h where h.space_id=p_space
      on conflict (space_id,country_code) do nothing;
    insert into public.space_tags(space_id,label,created_by)
      select personal,t.label,p_user from public.space_tags t where t.space_id=p_space
      on conflict (space_id,label) do nothing;
    -- Invitations already sent stay valid and keep their expiry.
    update public.space_invitations set space_id=personal
      where space_id=p_space and invited_by=p_user and accepted_at is null;
    for r in
      select c.conrelid::regclass as tbl, a.attname as col, c.conrelid as oid
      from pg_catalog.pg_constraint c
      join pg_catalog.pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
      join pg_catalog.pg_class t on t.oid=c.conrelid
      where c.contype='f' and c.confrelid='public.spaces'::regclass
        and t.relnamespace='public'::regnamespace
        -- Handled above, or traces of the space rather than something written.
        and t.relname not in ('space_members','space_invitations','space_tags',
          'space_holiday_sources','space_notifications','record_action_history',
          'qa_archive_job_progress')
      order by t.relname
    loop
      select a.attname into person_col from pg_catalog.pg_attribute a
        where a.attrelid=r.oid and a.attname in ('created_by','author_id','user_id','owner_id')
          and not a.attisdropped limit 1;
      if person_col is not null and exists(select 1 from pg_catalog.pg_attribute a
          where a.attrelid=r.oid and a.attname='private_space_id' and not a.attisdropped) then
        execute format('update %s set private_space_id=$1, space_id=null%s where space_id=$2 and %I=$1',
          r.tbl,
          case when exists(select 1 from pg_catalog.pg_attribute a where a.attrelid=r.oid
            and a.attname='visibility' and not a.attisdropped) then ', visibility=''private''' else '' end,
          person_col) using p_user,p_space;
      end if;
      execute format('select exists(select 1 from %s where %I=$1)',r.tbl,r.col)
        into left_over using p_space;
      if left_over then
        raise exception 'left over in %',r.tbl using errcode='OS363';
      end if;
    end loop;
    delete from public.spaces where id=p_space;
    return true;
  exception
    when sqlstate 'OS363' or check_violation or unique_violation or foreign_key_violation
      or insufficient_privilege or raise_exception then
      return false;
  end;
end $fn$;
revoke all on function private.close_solo_space(uuid,uuid) from public,anon,authenticated;

-- New app versions call this when they find themselves alone in a shared space.
create or replace function private.leave_empty_space()
returns boolean language plpgsql security definer set search_path='' as $fn$
declare me uuid:=auth.uid(); solo uuid;
begin
  if me is null then raise exception 'Sign in required' using errcode='28000'; end if;
  perform private.lock_people(me);
  if private.qa_account_pending_delete(me) then return false; end if;
  solo:=private.own_solo_space(me);
  if solo is null then return false; end if;
  return private.close_solo_space(me,solo);
end $fn$;
revoke all on function private.leave_empty_space() from public,anon;
grant execute on function private.leave_empty_space() to authenticated;
create or replace function public.leave_empty_space()
returns boolean language sql set search_path='' as $fn$ select private.leave_empty_space() $fn$;
revoke all on function public.leave_empty_space() from public,anon;
grant execute on function public.leave_empty_space() to authenticated;

-- ------------------------------------------------------------ 4. accepting

create or replace function private.accept_invitation(p_token text)
returns uuid language plpgsql security definer set search_path='' as $fn$
declare
 me uuid := auth.uid();
 inv public.space_invitations%rowtype;
 verified_email text;
 mine uuid;
 shared uuid;
begin
 if me is null then raise exception 'Sign in required'; end if;
 select lower(email) into verified_email from auth.users
 where id=me and email_confirmed_at is not null;
 if verified_email is null then
   raise exception 'Verify your account email before joining'; end if;
 select * into inv from public.space_invitations
 where token=lower(btrim(p_token));
 if not found then raise exception 'Invitation is invalid or expired'; end if;
 if inv.invited_by=me then raise exception 'You cannot join your own invitation'; end if;
 -- Two people accepting each other at the same moment wait for one another here.
 perform private.lock_people(me,inv.invited_by);
 if private.is_paired(me) then raise exception 'You already belong to a space'; end if;
 select * into inv from public.space_invitations where id=inv.id for update;
 if not found or inv.accepted_at is not null or inv.revoked_at is not null
     or inv.expires_at<=now() then
   raise exception 'Invitation is invalid or expired'; end if;
 if inv.invited_email is null or inv.invited_email<>verified_email then
   raise exception 'This invitation is for a different verified email'; end if;
 if private.is_paired(inv.invited_by) then
   raise exception 'This space is already full'; end if;

 mine:=private.own_solo_space(me);
 if mine is not null and not private.close_solo_space(me,mine) then
   raise exception 'Your space still has items in it. Please contact support before joining. Nothing was changed.';
 end if;
 if exists(select 1 from public.space_members where user_id=me) then
   raise exception 'You already belong to a space'; end if;

 -- Older app versions made the sender's shared space before inviting.
 shared:=private.own_solo_space(inv.invited_by);
 if shared is null then
   insert into public.spaces(created_by) values(inv.invited_by) returning id into shared;
   insert into public.space_members(space_id,user_id) values(shared,inv.invited_by);
 end if;
 insert into public.space_members(space_id,user_id) values(shared,me);
 update public.space_invitations set space_id=shared,accepted_by=me,
   accepted_at=now(),delivery_status='accepted' where id=inv.id;
 update public.space_invitations set revoked_at=now(),delivery_status='revoked'
 where invited_by in (me,inv.invited_by) and id<>inv.id
   and accepted_at is null and revoked_at is null;
 return shared;
end $fn$;

-- -------------------------------------------------------------- 5. leaving

-- As before (renamed by 0315), except that either partner may leave.
CREATE OR REPLACE FUNCTION private.qa_close_relationship_v2_core(p_space uuid, p_action text, p_confirmation text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE me uuid:=auth.uid();
 owner_id uuid;legacy_personal_owner uuid;participants uuid[];member_count int;
 rec record;before_count bigint;after_count bigint;
 before_counts jsonb:='{}'::jsonb;file_count int;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.qa_relationship_v2_gate g
   WHERE g.id=1 AND g.enabled) THEN
  RAISE EXCEPTION 'OneSpace relationship deletion is not enabled'
   USING ERRCODE='42501';
 END IF;
 IF me IS NULL OR p_space IS NULL OR
  p_confirmation IS DISTINCT FROM 'DELETE SHARED CONTENT' OR
  p_action NOT IN('remove_partner','leave_space','delete_space') THEN
  RAISE EXCEPTION 'Signed-in account, existing space and explicit irreversible confirmation are required'
    USING ERRCODE='42501';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(p_space::text,0));
 SELECT s.created_by,s.personal_owner INTO owner_id,legacy_personal_owner FROM public.spaces s
   WHERE s.id=p_space FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Shared relationship no longer exists'
    USING ERRCODE='42501';END IF;
 IF legacy_personal_owner IS NOT NULL THEN
  RAISE EXCEPTION 'Personal solo spaces cannot be removed by couple lifecycle operations'
   USING ERRCODE='42501';
 END IF;
 SELECT count(*),array_agg(user_id ORDER BY user_id) INTO member_count,participants
 FROM public.space_members WHERE space_id=p_space;
 IF member_count NOT BETWEEN 1 AND 2 OR me<>ALL(participants) THEN
   RAISE EXCEPTION 'Account does not belong to this current space'
    USING ERRCODE='42501';
 END IF;
 IF p_action='remove_partner' AND (me<>owner_id OR member_count<>2) THEN
   RAISE EXCEPTION 'Only the paired owner can remove their current partner'
     USING ERRCODE='42501';END IF;
 IF p_action='leave_space' AND member_count<>2 THEN
   RAISE EXCEPTION 'Only a paired space can be left'
     USING ERRCODE='42501';END IF;
 IF p_action='delete_space' AND me<>owner_id THEN
   RAISE EXCEPTION 'Only the owner can delete their shared space'
     USING ERRCODE='42501';END IF;
 IF (SELECT count(*) FROM public.user_private_spaces ps
   WHERE ps.owner_id=ANY(participants))<>member_count THEN
   RAISE EXCEPTION 'Cannot separate: an account-owned personal namespace is missing'
    USING ERRCODE='42501';END IF;
 -- Preserve all private families, including those without an active UI.
 FOR rec IN
  SELECT c.table_name FROM information_schema.columns c
  WHERE c.table_schema='public'
  GROUP BY c.table_name HAVING bool_or(c.column_name='private_space_id')
 LOOP
  EXECUTE format('SELECT count(*) FROM public.%I WHERE private_space_id=ANY($1)',
    rec.table_name) INTO before_count USING participants;
  before_counts:=before_counts||jsonb_build_object(rec.table_name,before_count);
 END LOOP;

 -- Capture authorized couple media pointers before parent cascading deletes.
 INSERT INTO public.qa_shared_media_purge_queue(space_id,bucket_id,object_path)
 SELECT p_space,'onespace-note-images',n.object_path FROM public.note_images n
 JOIN public.notes parent ON parent.id=n.note_id
 WHERE parent.space_id=p_space AND parent.private_space_id IS NULL
   AND n.storage_bucket_id='onespace-note-images'
 ON CONFLICT DO NOTHING;
 INSERT INTO public.qa_shared_media_purge_queue(space_id,bucket_id,object_path)
 SELECT p_space,'onespace-memory-photos',f.object_path FROM public.memory_photos f
 JOIN public.memories parent ON parent.id=f.memory_id
 WHERE parent.space_id=p_space AND parent.private_space_id IS NULL
   AND f.storage_bucket_id='onespace-memory-photos'
 ON CONFLICT DO NOTHING;
 INSERT INTO public.qa_shared_media_purge_queue(space_id,bucket_id,object_path)
 SELECT p_space,'onespace-trip-documents',d.object_path FROM public.trip_attachments d
 JOIN public.shared_trips parent ON parent.id=d.trip_id
 WHERE parent.space_id=p_space AND parent.private_space_id IS NULL
   AND d.storage_bucket_id='onespace-trip-documents'
 ON CONFLICT DO NOTHING;
 INSERT INTO public.qa_shared_media_purge_queue(space_id,bucket_id,object_path)
 SELECT p_space,o.bucket_id,o.name FROM storage.objects o
 WHERE o.bucket_id IN('onespace-activity-media','onespace-activity-voice')
  AND EXISTS(SELECT 1 FROM public.activities a
   WHERE a.id::text=split_part(o.name,'/',1)
    AND a.space_id=p_space AND a.private_space_id IS NULL)
 ON CONFLICT DO NOTHING;
 INSERT INTO public.qa_shared_media_purge_queue(space_id,bucket_id,object_path)
 SELECT p_space,'onespace-share-in',i.file_path FROM public.items_to_sort i
 WHERE i.space_id=p_space AND i.private_space_id IS NULL
   AND i.file_path IS NOT NULL
 ON CONFLICT DO NOTHING;
 SELECT count(*) INTO file_count
  FROM public.qa_shared_media_purge_queue
  WHERE space_id=p_space AND deleted_at IS NULL;
 -- Retain relationship provenance for any member with an active account
 -- deletion request, including requests still in the cancellable grace.
 -- The finalizer must await BOTH partners' shared Storage bytes, not just
 -- files owned by the account currently being deleted.
 UPDATE public.account_deletion_requests r SET closing_space_id=p_space
 WHERE r.user_id=ANY(participants)
   AND r.cancelled_at IS NULL AND r.completed_at IS NULL;
 DELETE FROM public.spaces s WHERE s.id=p_space;
 IF NOT FOUND THEN RAISE EXCEPTION 'Relationship deletion failed; rolled back'
  USING ERRCODE='42501';END IF;
 IF EXISTS(SELECT 1 FROM public.space_members WHERE space_id=p_space) THEN
  RAISE EXCEPTION 'Former pair membership remains; rolled back'
   USING ERRCODE='42501';END IF;
 IF (SELECT count(*) FROM public.user_private_spaces ps
   WHERE ps.owner_id=ANY(participants))<>member_count THEN
  RAISE EXCEPTION 'Personal namespace was lost; entire deletion rolled back'
   USING ERRCODE='42501';END IF;
 FOR rec IN
  SELECT c.table_name FROM information_schema.columns c
  WHERE c.table_schema='public'
  GROUP BY c.table_name HAVING bool_or(c.column_name='private_space_id')
 LOOP
  EXECUTE format('SELECT count(*) FROM public.%I WHERE private_space_id=ANY($1)',
   rec.table_name) INTO after_count USING participants;
  IF after_count IS DISTINCT FROM (before_counts->>rec.table_name)::bigint THEN
   RAISE EXCEPTION 'Personal content count changed in %, entire deletion rolled back',
    rec.table_name USING ERRCODE='42501';
  END IF;
 END LOOP;
 RETURN jsonb_build_object('status','shared_db_removed_storage_purge_pending',
  'space_id',p_space,'members_unpaired',member_count,
  'media_files_queued',file_count,'action',p_action);
END $function$;

-- As 0315, except that nobody gets a new empty shared space afterwards.
create or replace function private.qa_close_relationship_v2(p_space uuid, p_action text, p_confirmation text)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare me uuid:=auth.uid(); other uuid; members int; my_name text;
 by_deletion boolean; result jsonb;
 next_step constant text:='You can keep using OneSpace on your own, join a partner or invite one.'
   ' Shared items were removed. Private items are safe.';
begin
 select count(*) into members from public.space_members m where m.space_id=p_space;
 select m.user_id into other from public.space_members m
  where m.space_id=p_space and m.user_id<>me limit 1;

 result:=private.qa_close_relationship_v2_core(p_space,p_action,p_confirmation);
 if members<>2 or other is null then return result; end if;

 my_name:=private.qa_first_name(me,'Your partner');
 by_deletion:=exists(select 1 from public.account_deletion_requests r
   where r.user_id=me and r.cancelled_at is null and r.completed_at is null
     and r.purge_after<=now());
 if by_deletion then
  insert into public.account_notices(user_id,kind,title,body) values(other,
   'partner_deleted_account',my_name||' deleted their account',next_step);
 else
  insert into public.account_notices(user_id,kind,title,body) values
   (me,'you_left','You left your shared space',next_step),
   (other,'partner_left',my_name||' left your shared space',next_step);
 end if;
 return result;
end $fn$;

CREATE OR REPLACE FUNCTION private.my_space_lifecycle_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me uuid := auth.uid();
  sid uuid;
  owner_id uuid;
  member_count integer;
  archive_count integer := 0;
  expected_count integer := 0;
  pending jsonb;
begin
  if me is null then raise exception 'Sign in required'; end if;
  if (select count(*) from public.space_members where user_id=me) > 1 then
    raise exception 'Multiple active memberships require support';
  end if;
  select sm.space_id, s.created_by into sid,owner_id
  from public.space_members sm join public.spaces s on s.id=sm.space_id
  where sm.user_id=me limit 1;
  if sid is null then return jsonb_build_object('has_space',false,
    'role','unpaired','member_count',0,'can_leave',false,
    'can_remove_partner',false,'can_delete_space',false,
    'active_job',null,'archives_expected',0,'archives_verified',0,
    'safe_to_finalize',false); end if;
  select count(*) into member_count from public.space_members where space_id=sid;
  expected_count := member_count*2;
  select count(distinct (a.recipient_id,a.archive_kind)) into archive_count
  from public.space_archives a
  where a.old_space_id=sid
    and a.recipient_id in (select user_id from public.space_members where space_id=sid)
    and a.archive_kind in ('private','shared')
    and a.encrypted_bytes_verified
    and a.ciphertext_sha256 ~ '^[0-9a-f]{64}$'
    and a.byte_length>0
    and a.ready_at is not null
    and a.status in ('ready','purge_due')
    and (a.status<>'ready' or a.expires_at>now())
    and exists (select 1 from storage.objects o
      where o.bucket_id='onespace-archives' and o.name=a.encrypted_object_path);
  select jsonb_build_object('id',j.id,'action',j.action,'status',j.status,
    'requested_by_me',j.requested_by=me,'requested_at',j.requested_at)
    into pending
  from public.space_lifecycle_jobs j
  where j.original_space_id=sid and j.status not in ('completed','failed','cancelled')
  order by j.requested_at desc limit 1;
  return jsonb_build_object('has_space',true,'role',case when owner_id=me then 'owner' else 'partner' end,
    'member_count',member_count,'can_leave',member_count=2,
    'can_remove_partner',owner_id=me and member_count=2,
    'can_delete_space',owner_id=me,'active_job',pending,
    'archives_expected',expected_count,'archives_verified',archive_count,
    'safe_to_finalize',false,
    'reason','Actual separation requires verified encrypted private/shared exports, media integrity and an authorized transition worker');
end $function$;

-- ------------------------------------- 6. special dates in the private space

create or replace function private.special_date_check()
returns trigger language plpgsql security definer set search_path='' as $fn$
begin
  if new.person_id is not null
     and not exists(select 1 from public.space_members m
       where m.space_id=new.space_id and m.user_id=new.person_id)
     and not exists(select 1 from public.spaces s
       where s.id=new.space_id and s.personal_owner=new.person_id) then
    raise exception 'The person must be a member of this space';
  end if;
  if tg_op='UPDATE' and new.space_id is distinct from old.space_id
     and auth.uid() is not null and old.created_by is distinct from auth.uid() then
    raise exception 'Only the person who added this date can move it' using errcode='42501';
  end if;
  if tg_op='UPDATE' and new.created_by is distinct from old.created_by and auth.uid() is not null then
    raise exception 'The person who added this date cannot change' using errcode='42501';
  end if;
  if make_date(2000, new.month, 1) + (new.day - 1) * interval '1 day' >= make_date(2000, new.month, 1) + interval '1 month' then
    raise exception 'That day does not exist in this month';
  end if;
  new.updated_at:=now();
  return new;
end $fn$;

-- my_space_ids is the shared space plus the person's own private space.
drop policy if exists special_dates_select on public.space_special_dates;
create policy special_dates_select on public.space_special_dates for select to authenticated
  using (space_id = any ((select private.my_space_ids())::uuid[]));
drop policy if exists special_dates_insert on public.space_special_dates;
create policy special_dates_insert on public.space_special_dates for insert to authenticated
  with check (created_by=(select auth.uid())
    and space_id = any ((select private.my_space_ids())::uuid[]));
drop policy if exists special_dates_update on public.space_special_dates;
create policy special_dates_update on public.space_special_dates for update to authenticated
  using (space_id = any ((select private.my_space_ids())::uuid[]))
  with check (space_id = any ((select private.my_space_ids())::uuid[]));

-- --------------------------------------------- 7. Today without a partner

-- The body of get_home_snapshot_v2 for one given space (row security applies).
CREATE OR REPLACE FUNCTION private.home_snapshot(p_space uuid, p_today date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
select jsonb_build_object(
 'space_id',s.id,
 'space_name',s.name,
 'is_private_space',s.personal_owner is not null,
 'relationship_mode',s.relationship_mode,
 'last_met_on',s.last_met_on,
 'next_meet_on',s.next_meet_on,
 'member_count', case when s.personal_owner is not null then 1 else
   (select count(*)::int from public.space_members m where m.space_id=s.id) end,
 'members', (select coalesce(jsonb_agg(jsonb_build_object(
     'user_id',m.user_id,
     'name',coalesce(p.display_name,'Member'),
     'time_zone',p.time_zone,
     'city_weather_shared',p.city_weather_shared,
     'city_name',case when p.city_weather_shared then p.city_name end,
     'temperature_c',case when p.city_weather_shared then p.temperature_c end,
     'weather_code',case when p.city_weather_shared then p.weather_code end,
     'weather_updated_at',case when p.city_weather_shared then p.weather_updated_at end,
     'weather_city_id',case when p.city_weather_shared then p.weather_city_id end,
     'weather_high_c',case when p.city_weather_shared then p.weather_high_c end,
     'weather_low_c',case when p.city_weather_shared then p.weather_low_c end,
     'weather_rain_pct',case when p.city_weather_shared then p.weather_rain_pct end,
     'is_me',m.user_id=(select auth.uid())
   ) order by m.joined_at,m.user_id),'[]'::jsonb)
   from (select sm.user_id,sm.joined_at from public.space_members sm where sm.space_id=s.id
         union all
         -- A private space has no membership row: its one person is its owner.
         select s.personal_owner,s.created_at where s.personal_owner is not null) m
   left join public.profiles p on p.id=m.user_id),
 'pending_invitation_expires_at',
   (select i.expires_at from public.space_invitations i
     where i.space_id=s.id and i.invited_by=(select auth.uid())
       and i.revoked_at is null and i.accepted_at is null
       and i.expires_at > now() order by i.created_at desc limit 1),
 'open_shared_tasks', (select count(*)::int from public.tasks t
   where t.space_id=s.id and t.migrated_to_list is null and t.visibility='shared' and t.status='open'),
 'assigned_to_me', (select count(*)::int from public.tasks t
   where t.space_id=s.id and t.migrated_to_list is null and t.visibility='shared' and t.status='open'
     and t.assigned_to=(select auth.uid())),
 'my_private_tasks', (select count(*)::int from public.tasks t
   where t.space_id=s.id and t.migrated_to_list is null and t.visibility='private' and t.status='open'
     and t.created_by=(select auth.uid())),
 'completed_shared_tasks', (select count(*)::int from public.tasks t
   where t.space_id=s.id and t.migrated_to_list is null and t.visibility='shared' and t.status='completed'),
 'shopping_lists', 0,
 'other_lists', 0,
 'notes', (select count(*)::int from public.notes n
   where n.space_id=s.id and n.archived_at is null),
 'memories_count', (select count(*)::int from public.memories m
   where m.space_id=s.id and m.archived_at is null),
 'calendar_entries', (select count(*)::int from public.space_events e
   where e.space_id=s.id and e.archived_at is null),
 'active_goals', (select count(*)::int from public.goals g
   where g.space_id=s.id and g.archived_at is null and g.status='active'),
 'completed_goals', (select count(*)::int from public.goals g
   where g.space_id=s.id and g.archived_at is null and g.status='achieved'),
 'recent_checkins', (select count(*)::int from public.daily_checkins c
   where c.space_id=s.id and c.checkin_date >= p_today-interval '7 days'),
 'active_activities', (select count(*)::int from public.activities a
   where a.space_id=s.id and a.archived_at is null
     and a.stage not in ('completed','cancelled')),
 'completed_activities', (select count(*)::int from public.activities a
   where a.space_id=s.id and a.archived_at is null
     and a.stage in ('completed','cancelled')),
 'important_activities', (select count(*)::int from public.activities a
   where a.space_id=s.id and a.archived_at is null
     and a.priority in ('high','urgent')
     and a.stage not in ('completed','cancelled')),
 'upcoming_activities', (select count(*)::int from public.activities a
   where a.space_id=s.id and a.archived_at is null
     and a.stage not in ('completed','cancelled')
     and a.due_on between p_today and p_today+7),
 'focus_items',(
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',q.id,'activity_id',q.activity_id,'title',q.title,'kind',q.kind,
  'due_on',q.due_on,'priority',q.priority)
  order by q.rank,q.due_on nulls last),'[]'::jsonb)
 from(
   select v.*, case when v.due_on<p_today then 0
    when v.due_on=p_today then 1 when v.kind='reminder' then 2
    when v.priority in ('urgent','high') then 3 else 4 end as rank
   from(
    select a.id,a.id as activity_id,a.title,'activity'::text as kind,a.due_on,a.priority
    from public.activities a
    left join public.activity_attention_snoozes z
     on z.activity_id=a.id and z.component_id is null
       and z.user_id=(select auth.uid())
    where a.space_id=s.id and a.archived_at is null
      and a.stage not in ('completed','cancelled')
      and (a.due_on<=p_today+14 or a.priority in ('high','urgent'))
      and (z.snoozed_until is null or z.snoozed_until<p_today)
    union all
    select c.id,a.id,coalesce(nullif(c.label,''),a.title),
      'reminder'::text,parsed.due_on,a.priority
    from public.activity_components c
    join public.activities a on a.id=c.activity_id
    cross join lateral (
      select case when pg_catalog.pg_input_is_valid(c.payload->>'value','date')
        then (c.payload->>'value')::date end as due_on
    ) parsed
    left join public.activity_attention_snoozes z
     on z.activity_id=a.id and z.component_id=c.id
       and z.user_id=(select auth.uid())
    where a.space_id=s.id and a.archived_at is null
      and a.stage not in ('completed','cancelled')
      and c.archived_at is null and c.kind='reminder'
      and coalesce(c.payload->>'status','open')<>'done'
      and parsed.due_on<=p_today+14
      and (z.snoozed_until is null or z.snoozed_until<p_today)
   ) v order by rank,due_on nulls last limit 14
 ) q
),
'next_events',(
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',e.id,'title',e.title,'event_date',e.event_date,
  'kind',e.kind,'recurrence',e.recurrence,'repeat_rule',e.repeat_rule)
  order by e.updated_at desc),'[]'::jsonb)
 from(
  select ev.id,ev.title,ev.event_date,ev.kind,ev.recurrence,ev.repeat_rule,ev.updated_at
  from public.space_events ev
  where ev.space_id=s.id and ev.archived_at is null
    and (ev.recurrence='yearly' or ev.repeat_rule is not null
      or ev.event_date between p_today-1 and p_today+14)
  order by ev.updated_at desc limit 100
 ) e
),
 'recent_activity_comments', (
   select coalesce(jsonb_agg(row_data order by changed_at desc),'[]'::jsonb)
   from (
     select jsonb_build_object(
        'activity_id',a.id,'activity',a.title,
        'message',left(c.body,180),'author',coalesce(p.display_name,'Partner'),
        'created_at',c.created_at) as row_data,
       c.created_at as changed_at
     from public.activity_comments c
     join public.activities a on a.id=c.activity_id
     left join public.profiles p on p.id=c.author_id
     where a.space_id=s.id
     order by c.created_at desc limit 5
   ) recent
 )
)
from public.spaces s
where s.id=p_space
 and p_today between date '2000-01-01' and date '2100-12-31'
limit 1;
$function$;
revoke all on function private.home_snapshot(uuid,date) from public,anon;
grant execute on function private.home_snapshot(uuid,date) to authenticated,service_role;

create or replace function public.get_home_snapshot_v2(p_today date)
returns jsonb language sql stable set search_path='' as $fn$
  select private.home_snapshot(own.space_id,p_today) - 'is_private_space'
  from public.space_members own where own.user_id=(select auth.uid()) limit 1
$fn$;

-- The body of onespace_today for one given snapshot.
CREATE OR REPLACE FUNCTION private.today_payload(p_snap jsonb, p_today date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 with me as (select auth.uid() as id),
 unread as (
   select n.* from public.space_notifications n, me
   where n.recipient_id=me.id and n.read_at is null and n.actor_id<>me.id
 )
 select case when snap is null then null else
  snap || jsonb_build_object(
   'attention', public.onespace_my_attention(p_today),
   'coming_up', public.onespace_coming_up(p_today),
   'since_away', jsonb_build_object(
     'total',(select count(*) from unread),
     'items',(select coalesce(jsonb_agg(jsonb_build_object(
        'id',u.id,'kind',u.kind,'object_kind',u.object_kind,'object_id',u.object_id,
        'activity_id',u.activity_id,'calendar_event_id',u.calendar_event_id,
        'experience_id',u.experience_id,'trip_id',u.trip_id,'occasion_id',u.occasion_id,
        'memory_id',u.memory_id,'space_id',u.space_id,'action',u.action,
        'title',coalesce(u.push_title,u.headline),'body',u.push_body,
        'batch_count',u.batch_count,'created_at',u.created_at) order by u.created_at desc),'[]'::jsonb)
      from (select * from unread order by created_at desc limit 5) u)),
   'badges', jsonb_build_object(
     'letters',(select count(*) from unread where kind='letter'),
     'notifications',(select count(*) from unread),
     'items_to_sort',(select count(*) from public.items_to_sort i
        where (i.space_id=(snap->>'space_id')::uuid
               or ((p_snap->>'is_private_space')::boolean and i.private_space_id=auth.uid())
               or i.space_id=(select s2.id from public.spaces s2 where s2.personal_owner=auth.uid()))
          and i.sorted_at is null and i.archived_at is null)),
   'schedules',(select coalesce(jsonb_agg(jsonb_build_object(
      'user_id',p.id,'is_me',p.id=(select id from me),'time_zone',p.time_zone,
      'work_start',p.work_start_local,'work_end',p.work_end_local,
      'sleep_start',p.sleep_start_local,'sleep_end',p.sleep_end_local,
      'work_days',to_jsonb(p.work_days))),'[]'::jsonb)
     from public.space_members m join public.profiles p on p.id=m.user_id
     where m.space_id=(snap->>'space_id')::uuid),
   'last_love_sent_at',(select max(g.created_at) from public.partner_gestures g
      where g.space_id=(snap->>'space_id')::uuid and g.sender_id=auth.uid()),
   'on_this_day',(select jsonb_build_object('id',m.id,'title',m.title,
      'memory_date',m.memory_date,'years_ago',extract(year from p_today)::int-extract(year from m.memory_date)::int)
     from public.memories m
     where (m.space_id=(snap->>'space_id')::uuid
            or ((p_snap->>'is_private_space')::boolean and m.private_space_id=auth.uid())
            or m.space_id=(select s2.id from public.spaces s2 where s2.personal_owner=auth.uid()))
       and m.archived_at is null
       and extract(month from m.memory_date)=extract(month from p_today)
       and extract(day from m.memory_date)=extract(day from p_today)
       and m.memory_date<p_today
     order by m.memory_date desc limit 1),
   'active_trip',(select jsonb_build_object('id',t.id,'title',t.title,
      'destination',t.destination,'start_on',t.start_on,'end_on',t.end_on,'status',t.status)
     from public.shared_trips t
     where t.space_id=(snap->>'space_id')::uuid and t.archived_at is null
       and t.visibility='shared' and t.status not in ('cancelled','completed')
       and (t.status='traveling' or (t.start_on is not null and p_today between t.start_on and coalesce(t.end_on,t.start_on)))
     order by t.start_on nulls last limit 1)
  ) end
 from (select p_snap as snap offset 0) s
$function$;
revoke all on function private.today_payload(jsonb,date) from public,anon;
grant execute on function private.today_payload(jsonb,date) to authenticated,service_role;

create or replace function public.onespace_today(p_today date)
returns jsonb language sql stable set search_path='' as $fn$
  select private.today_payload(public.get_home_snapshot_v2(p_today),p_today)
$fn$;

-- What new app versions ask: the shared space, or the private one without it.
create or replace function public.onespace_my_today(p_today date)
returns jsonb language sql stable set search_path='' as $fn$
  select private.today_payload(private.home_snapshot(coalesce(
    (select m.space_id from public.space_members m where m.user_id=(select auth.uid()) limit 1),
    (select s.id from public.spaces s where s.personal_owner=(select auth.uid()))),p_today),p_today)
$fn$;
revoke all on function public.onespace_my_today(date) from public,anon;
grant execute on function public.onespace_my_today(date) to authenticated;

-- ------------------------------------------------------------- 8. searching

-- As 0337, plus the person's own private trips, experiences, occasions and
-- items to sort. Row security still decides what is found.
CREATE OR REPLACE FUNCTION public.search_everything(p_term text, p_section text DEFAULT 'All'::text, p_couple uuid DEFAULT NULL::uuid)
 RETURNS TABLE(ord integer, kind text, id uuid, title text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare t text := left(btrim(coalesce(p_term, '')), 100); p text; s text := coalesce(p_section, 'All');
begin
  if char_length(t) < 2 then return; end if;
  p := '%' || replace(replace(replace(t, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  return query
  (select 0, 'Activity'::text, a.id, a.title::text from public.activities a
    where s in ('All','Activity') and a.archived_at is null and a.title ilike p order by a.updated_at desc limit 12)
  union all (select 1, 'Calendar', e.id, e.title::text from public.space_events e
    where s in ('All','Calendar') and e.archived_at is null and e.title ilike p order by e.event_date limit 12)
  union all (select 2, 'To-do', k.id, k.title::text from public.tasks k
    where s in ('All','To-do') and k.migrated_to_list is null and k.title ilike p limit 12)
  union all (select 3, 'Note', n.id, n.title::text from public.notes n
    where s in ('All','Note') and n.archived_at is null and n.title ilike p limit 12)
  union all (select 4, 'Letter', l.id, l.title::text from public.couple_letters l
    where s in ('All','Letter') and p_couple is not null and l.space_id = p_couple and l.status = 'sent' and l.title ilike p limit 12)
  union all (select 5, 'Tag', c.activity_id, '#' || c.label from public.activity_components c
    join public.activities a on a.id = c.activity_id
    where s in ('All','Tag') and c.kind = 'tag' and c.archived_at is null and a.archived_at is null and c.label ilike p limit 12)
  union all (select 6, 'Trip', r.id, r.title::text from public.shared_trips r
    where s in ('All','Trip') and p_couple is not null and (r.space_id = p_couple or r.private_space_id = (select auth.uid())) and r.archived_at is null and r.title ilike p limit 12)
  union all (select 7, 'Experience', x.id, x.title::text from public.shared_experiences x
    where s in ('All','Experience') and p_couple is not null and (x.space_id = p_couple or x.private_space_id = (select auth.uid())) and x.archived_at is null and x.title ilike p limit 12)
  union all (select 8, 'Trip item', i.trip_id, i.title::text from public.trip_items i
    where s in ('All','Trip item') and p_couple is not null and i.archived_at is null and i.title ilike p limit 12)
  union all (select 9, 'Travel document', d.trip_id, d.title::text from public.trip_attachments d
    where s in ('All','Travel document') and p_couple is not null and d.archived_at is null and d.title ilike p limit 12)
  union all (select 10, 'Occasion', o.id, o.title::text from public.occasion_plans o
    where s in ('All','Occasion') and p_couple is not null and (o.space_id = p_couple or o.private_space_id = (select auth.uid())) and o.archived_at is null and o.title ilike p limit 12)
  union all (select 11, 'Reminder', m.id, m.title::text from public.reminders m
    where s in ('All','Reminder') and m.archived_at is null and m.title ilike p limit 12)
  union all (select 12, 'Memory', y.id, y.title::text from public.memories y
    where s in ('All','Memory') and y.archived_at is null and y.title ilike p limit 12)
  union all (select 13, 'Activity', a.id, a.title::text from public.activities a
    where s in ('All','Activity') and a.archived_at is null and a.body ilike p limit 12)
  union all (select 14, 'Calendar', e.id, e.title::text from public.space_events e
    where s in ('All','Calendar') and e.archived_at is null and e.details ilike p limit 12)
  union all (select 15, 'Experience', x.id, x.title::text from public.shared_experiences x
    where s in ('All','Experience') and p_couple is not null and (x.space_id = p_couple or x.private_space_id = (select auth.uid())) and x.archived_at is null and x.description ilike p limit 12)
  union all (select 16, 'Note', n.id, n.title::text from public.notes n
    where s in ('All','Note') and n.archived_at is null and n.body ilike p limit 12)
  union all (select 17, 'Memory', y.id, y.title::text from public.memories y
    where s in ('All','Memory') and y.archived_at is null and y.body ilike p limit 12)
  union all (select 18, 'Reminder', m.id, m.title::text from public.reminders m
    where s in ('All','Reminder') and m.archived_at is null and m.details ilike p limit 12)
  union all (select 19, 'Contact', g.id, g.label::text from public.saved_contacts g
    where s in ('All','Contact') and g.archived_at is null and g.label ilike p limit 12)
  union all (select 20, 'Item to sort', z.id, z.title::text from public.items_to_sort z
    where s in ('All','Item to sort') and p_couple is not null and (z.space_id = p_couple or z.private_space_id = (select auth.uid())) and z.archived_at is null
      and z.sorted_at is null and z.title ilike p limit 12);
end $function$;
