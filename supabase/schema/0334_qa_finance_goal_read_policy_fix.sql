-- 0334 (28 Nov 2026): fix found by the QA access check of 0333. The read
-- policy of fin_goals looked the goal up again by id (private.fin_can_see_goal),
-- which cannot see a row being inserted, so "insert … returning" (what the app
-- does) failed with a row-level security error. The policy now checks the
-- row's own columns. QA first; Production at go-live.
drop policy if exists fin_goals_read on public.fin_goals;
create policy fin_goals_read on public.fin_goals for select to authenticated
  using ((private_space_id = (select auth.uid()) and created_by = (select auth.uid()))
    or (shared_with_partner and archived_at is null and private.qa_is_current_partner(created_by)));
