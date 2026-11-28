-- 0331 (28 Nov 2026): fix found when the first rates were collected on QA after 0330:
-- the variable "day" in private.fin_fx_collect() clashed with the column
-- fin_fx_rates.day ("column reference is ambiguous"), so no rates were stored.
-- Same function with the variable renamed. QA first; Production at go-live.
create or replace function private.fin_fx_collect()
returns text language plpgsql security definer set search_path to '' as $f$
declare r record; resp record; body jsonb; v_day date; clean jsonb; stored int := 0;
begin
  for r in select * from private.fin_fx_requests where processed_at is null order by requested_at loop
    select status_code, content, timed_out, error_msg into resp from net._http_response where id = r.id;
    if not found then
      if r.requested_at < now() - interval '10 minutes' then
        update private.fin_fx_requests set processed_at = now(), ok = false where id = r.id;
      end if;
      continue;
    end if;
    begin
      body := case when resp.status_code = 200 then resp.content::jsonb else null end;
    exception when others then body := null;
    end;
    if body is not null and jsonb_typeof(body->'usd') = 'object' and (body->>'date') ~ '^\d{4}-\d{2}-\d{2}$' then
      v_day := (body->>'date')::date;
      select coalesce(jsonb_object_agg(upper(k), v), '{}'::jsonb) into clean
        from jsonb_each_text(body->'usd') as e(k, v)
       where k ~ '^[a-z]{3}$' and v ~ '^[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?$' and v::numeric > 0;
      if (select count(*) from jsonb_object_keys(clean)) >= 100 then
        insert into public.fin_fx_rates(day, rates, source) values (v_day, clean, r.url)
          on conflict (day) do update set rates = excluded.rates, source = excluded.source, fetched_at = now();
        stored := stored + 1;
        update private.fin_fx_requests set processed_at = now(), ok = true where id = r.id;
        continue;
      end if;
    end if;
    update private.fin_fx_requests set processed_at = now(), ok = false where id = r.id;
    if r.url not like '%pages.dev%' then perform private.fin_fx_request(true); end if;
  end loop;
  if not exists (select 1 from public.fin_fx_rates where fetched_at > now() - interval '30 hours')
     and not exists (select 1 from private.fin_fx_requests where requested_at > now() - interval '1 hour') then
    perform private.fin_fx_request(false);
  end if;
  delete from public.fin_fx_rates where day < current_date - 800;
  delete from private.fin_fx_requests where requested_at < now() - interval '14 days';
  return format('stored %s', stored);
end $f$;
revoke all on function private.fin_fx_collect() from public, anon, authenticated;
