-- Avoid expanding question/exam RLS policies into a full scan for every
-- public comment-list query. The helper returns only whether one question
-- belongs to a published public exam; it does not expose answer keys or rows.
create schema if not exists internal;
revoke all on schema internal from public, anon, authenticated;
grant usage on schema internal to anon, authenticated;

create or replace function internal.is_public_question(p_question_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select exists (
    select 1
    from public.questions q
    join public.exams e on e.id = q.exam_id
    where q.id = p_question_id
      and e.status = 'published'
      and e.is_public
  )
$$;

alter function internal.is_public_question(uuid) owner to postgres;
revoke all on function internal.is_public_question(uuid)
  from public, anon, authenticated;
grant execute on function internal.is_public_question(uuid) to anon, authenticated;

drop policy if exists question_comments_public_read on public.question_comments;
create policy question_comments_public_read on public.question_comments
  for select to anon using (
    status = 'visible'
    and internal.is_public_question(question_id)
  );

drop policy if exists question_comments_authenticated_read on public.question_comments;
create policy question_comments_authenticated_read on public.question_comments
  for select to authenticated using (
    (
      status = 'visible'
      and internal.is_public_question(question_id)
    )
    or author_id = (select auth.uid())
    or (select private.is_moderator())
  );

notify pgrst, 'reload schema';
