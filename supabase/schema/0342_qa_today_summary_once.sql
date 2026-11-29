-- 0342 (29 Nov 2026, D147): Today builds its home summary once per call.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- onespace_today() read get_home_snapshot_v2() through a sub-select that the
-- planner folded into the outer query, so the summary was rebuilt for each of
-- its seven uses (~15 ms each). "offset 0" keeps the sub-select as one step:
-- the summary is built once. Same result (checked on QA: identical JSON),
-- owner's Today 160 ms -> 59 ms on the server.
do $today$
declare def text;
begin
  def := pg_get_functiondef('public.onespace_today(date)'::regprocedure);
  if position('get_home_snapshot_v2(p_today) as snap offset 0) s' in def) > 0 then
    raise notice '0342: already applied';
    return;
  end if;
  if position('get_home_snapshot_v2(p_today) as snap) s' in def) = 0 then
    raise exception '0342: onespace_today has an unexpected form; not changed';
  end if;
  execute replace(def, 'get_home_snapshot_v2(p_today) as snap) s',
                       'get_home_snapshot_v2(p_today) as snap offset 0) s');
end $today$;
