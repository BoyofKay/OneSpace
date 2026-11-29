-- 0343 (29 Nov 2026, D148): Finances' one call also says the partner's name.
-- QA first (ugwrpeduzyzrujkizqfo); Production only at go-live with the owner.
--
-- Owner, qa-0.1.491: "still loads slower than before the finance feature".
-- QA request log (6.5 minutes of use): fin_snapshot 27 times, and with each
-- one up to four look-ups one after another for the partner (membership, my
-- label for them, their name). The name now comes with the snapshot, the same
-- rule as the app used: my label for my partner, else their first name.
-- Runs as the caller, as before; row security on profiles applies.
do $snap$
declare def text;
  anchor constant text := '''partner_id'', partner,';
  addition constant text := '''partner_name'', case when partner is null then null else coalesce('
    || 'nullif(btrim((select p.partner_label from public.profiles p where p.id = me)), ''''), '
    || 'nullif(split_part(btrim(coalesce((select p.display_name from public.profiles p where p.id = partner), '''')), '' '', 1), '''')) end,'
    || chr(10) || '    ';
begin
  def := pg_get_functiondef('public.fin_snapshot(date[])'::regprocedure);
  if position('''partner_name''' in def) > 0 then
    raise notice '0343: already applied';
    return;
  end if;
  if position(anchor in def) = 0 then
    raise exception '0343: fin_snapshot has an unexpected form; not changed';
  end if;
  execute replace(def, anchor, addition || anchor);
end $snap$;
