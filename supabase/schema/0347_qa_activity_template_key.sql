-- QA first. Preserve the selected starter independently of editable steps.
-- Leave existing rows and their update timestamps untouched. Older clients
-- and activities without a template can continue to omit the column.
alter table public.activities
  add column if not exists template_key text
    constraint activities_template_key_check
    check (template_key in ('buy', 'find_service', 'plan_event', 'decide'));

notify pgrst, 'reload schema';
