-- 0345 (QA only, D158): the demo couple (Omar & Lina, screenshot robot) must accept the current terms.
-- private.demo_reset wrote terms_version '2026-11-22', so since the terms update of 2026-11-30 (D153)
-- every robot run stopped on the "Before you start" page. Rewrite only that literal in the live function
-- body (no other change). Bump it again whenever lib/features/auth/terms.dart termsVersion changes.
do $$
declare d text;
begin
  d := pg_get_functiondef('private.demo_reset(text)'::regprocedure);
  if position('''2026-11-22''' in d) = 0 then
    raise notice 'demo_reset already uses another terms version';
    return;
  end if;
  execute replace(d, '''2026-11-22''', '''2026-11-30''');
end $$;
