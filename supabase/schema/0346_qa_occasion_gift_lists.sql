-- QA first. Preserves the save RPC signature used by older phones.
-- Only this RPC writes proposal links. They have no client INSERT grant.
create or replace function public.save_occasion_proposal(
  p_plan_id uuid, p_title text, p_item_ids uuid[], p_notes text default ''
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  new_id uuid;
  matching integer;
begin
  if actor is null or p_plan_id is null or
     char_length(btrim(coalesce(p_title,''))) not between 1 and 120 or
     char_length(coalesce(p_notes,'')) > 1000 or
     coalesce(cardinality(p_item_ids),0) not between 1 and 100 then
    raise exception 'Select one or more products and a proposal name';
  end if;
  -- Account-private occasions never have space_members. Check the full
  -- scope here because the definer may bypass the table's read policies.
  perform 1 from public.occasion_plans p
   where p.id = p_plan_id and p.archived_at is null
     and p.status not in ('cancelled','celebrated')
     and ((p.visibility = 'private' and p.private_space_id = actor
           and p.created_by = actor and p.space_id is null)
       or (p.visibility = 'shared' and p.private_space_id is null
           and p.space_id is not null
           and exists (select 1 from public.space_members m
                        where m.space_id = p.space_id and m.user_id = actor)
           and (select count(*) from public.space_members m
                 where m.space_id = p.space_id) = 2))
   for share;
  if not found then
    raise exception 'Occasion unavailable' using errcode = '42501';
  end if;
  perform i.id from public.occasion_budget_items i
   where i.plan_id = p_plan_id and i.id = any(p_item_ids)
     and i.archived_at is null and i.status <> 'cancelled'
   order by i.id for share;
  get diagnostics matching = row_count;
  if matching <> cardinality(p_item_ids) then
    raise exception 'A selected product is unavailable or duplicated';
  end if;
  insert into public.occasion_proposals(plan_id,created_by,title,notes)
    values(p_plan_id,actor,btrim(p_title),coalesce(p_notes,''))
    returning id into new_id;
  insert into public.occasion_proposal_items(proposal_id,item_id)
    select new_id,unnest(p_item_ids);
  return new_id;
end $$;
revoke all on function public.save_occasion_proposal(uuid,text,uuid[],text) from public,anon;
grant execute on function public.save_occasion_proposal(uuid,text,uuid[],text) to authenticated;

-- Lock the visible plan to serialize list choices. RLS still applies to every
-- statement. A stale, excluded or removed option aborts the entire selection.
create or replace function public.use_occasion_proposal(
  p_plan_id uuid, p_proposal_id uuid
) returns integer language plpgsql security invoker set search_path = '' as $$
declare
  ids uuid[];
  matching integer;
  reserved integer;
  already_selected boolean;
begin
  if auth.uid() is null then
    raise exception 'Occasion unavailable' using errcode = '42501';
  end if;
  perform 1 from public.occasion_plans p where p.id = p_plan_id
    and p.archived_at is null and p.status not in ('cancelled','celebrated')
    for update;
  if not found then
    raise exception 'Occasion unavailable' using errcode = '42501';
  end if;
  select p.status = 'approved' into already_selected from public.occasion_proposals p
   where p.id = p_proposal_id and p.plan_id = p_plan_id for update;
  if not found then
    raise exception 'Gift list unavailable' using errcode = '42501';
  end if;
  select array_agg(l.item_id) into ids from public.occasion_proposal_items l
   where l.proposal_id = p_proposal_id;
  perform i.id from public.occasion_budget_items i
   where i.plan_id = p_plan_id and i.id = any(ids)
     and i.archived_at is null and i.status <> 'cancelled'
   order by i.id for update;
  get diagnostics matching = row_count;
  if matching = 0 or matching <> cardinality(ids) then
    raise exception 'A selected product is unavailable or duplicated';
  end if;
  update public.occasion_budget_items
     set status = 'planned'
   where plan_id = p_plan_id and id = any(ids)
     and status in ('wish','shortlisted') and archived_at is null;
  get diagnostics reserved = row_count;
  if already_selected then
    -- A retry must not emit another list update or change its timestamp.
    return reserved;
  end if;
  -- A different choice changes only the active label. Never discard a
  -- previous reservation, purchase, delivery detail or saved alternative.
  update public.occasion_proposals set status = 'superseded', updated_at = now()
   where plan_id = p_plan_id and id <> p_proposal_id and status = 'approved';
  update public.occasion_proposals set status = 'approved', updated_at = now()
   where plan_id = p_plan_id and id = p_proposal_id;
  if not found then
    raise exception 'Gift list unavailable' using errcode = '42501';
  end if;
  return reserved;
end $$;
revoke all on function public.use_occasion_proposal(uuid,uuid) from public,anon;
grant execute on function public.use_occasion_proposal(uuid,uuid) to authenticated;
