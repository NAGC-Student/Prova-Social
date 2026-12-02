do $$
begin
  if has_function_privilege(
    'anon',
    'public.submit_exam_attempt(uuid,jsonb,uuid[],integer)',
    'EXECUTE'
  ) or has_function_privilege(
    'anon',
    'public.submit_exam_attempt(uuid,jsonb,uuid[],integer,uuid)',
    'EXECUTE'
  ) or not has_function_privilege(
    'authenticated',
    'public.submit_exam_attempt(uuid,jsonb,uuid[],integer)',
    'EXECUTE'
  ) or not has_function_privilege(
    'authenticated',
    'public.submit_exam_attempt(uuid,jsonb,uuid[],integer,uuid)',
    'EXECUTE'
  ) then
    raise exception 'attempt RPC grants do not match the authenticated-only contract';
  end if;

  if to_regprocedure('public.is_moderator(uuid)') is not null
     or has_function_privilege('anon', 'private.is_moderator()', 'EXECUTE')
     or not has_function_privilege('authenticated', 'private.is_moderator()', 'EXECUTE') then
    raise exception 'moderator helper is not private and self-scoped';
  end if;

  if (select is_nullable from information_schema.columns
      where table_schema = 'public' and table_name = 'attempt_answers'
        and column_name = 'is_correct') <> 'YES' then
    raise exception 'discursive answer correctness must allow NULL';
  end if;

  if not has_column_privilege(
       'anon', 'public.questions', 'question_type', 'SELECT'
     )
     or not has_column_privilege(
       'authenticated', 'public.questions', 'question_type', 'SELECT'
     )
     or has_column_privilege(
       'anon', 'public.questions', 'expected_answer', 'SELECT'
     )
     or has_column_privilege(
       'authenticated', 'public.questions', 'expected_answer', 'SELECT'
     )
     or has_column_privilege(
       'anon', 'public.questions', 'rubric', 'SELECT'
     )
     or has_column_privilege(
       'authenticated', 'public.questions', 'rubric', 'SELECT'
     ) then
    raise exception 'public question type access leaked private grading fields';
  end if;

  if to_regclass('public.attempt_answers_attempt_question_uidx') is not null
     or to_regclass('public.attempt_answers_attempt_idx') is not null
     or to_regclass('public.exam_versions_exam_id_idx') is not null
     or to_regclass('public.exams_feed_idx') is not null
     or to_regclass('public.questions_exam_position_idx') is not null then
    raise exception 'a verified duplicate index remains';
  end if;

  if to_regclass('public.question_comments_moderated_by_idx') is null
     or to_regclass('public.question_reports_reporter_id_idx') is null
     or to_regclass('public.question_reports_reviewed_by_idx') is null
     or to_regclass('public.user_roles_granted_by_idx') is null then
    raise exception 'a foreign-key index is missing';
  end if;

  if (select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'question_comments'
        and cmd = 'SELECT') <> 2
     or (select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'question_comments'
        and cmd = 'UPDATE') <> 1
     or (select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'question_reports'
        and cmd = 'SELECT') <> 1
     or (select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'user_roles'
        and cmd = 'SELECT') <> 1
     or (select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'favorites') <> 1 then
    raise exception 'redundant RLS policies remain';
  end if;
end
$$;

begin;
insert into auth.users (id)
values ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee');

insert into public.exams (
  id, author_id, title, category, source_name, status, is_public
) values (
  'ffffffff-ffff-4fff-8fff-ffffffffffff',
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  'Discursive attempt regression',
  'Test',
  'Test fixture',
  'published',
  true
);

insert into public.questions (
  id, exam_id, position, statement, options, question_type
) values (
  '11111111-2222-4333-8444-555555555555',
  'ffffffff-ffff-4fff-8fff-ffffffffffff',
  1,
  'Explain the tested concept.',
  '[]'::jsonb,
  'discursive'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  true
);

do $$
declare
  result jsonb;
  v_attempt_id uuid;
begin
  result := public.submit_exam_attempt(
    'ffffffff-ffff-4fff-8fff-ffffffffffff',
    '{}'::jsonb,
    '{}'::uuid[],
    30
  );
  v_attempt_id := (result ->> 'attempt_id')::uuid;

  if v_attempt_id is null
     or (result ->> 'total')::integer <> 0
     or (result ->> 'correct')::integer <> 0
     or (result ->> 'score_percent')::integer <> 0 then
    raise exception 'discursive-only attempt must be saved without auto-scoring';
  end if;

  if not exists (
    select 1 from public.attempt_answers aa
    where aa.attempt_id = v_attempt_id
      and aa.question_id = '11111111-2222-4333-8444-555555555555'
      and aa.selected_index is null
      and aa.is_correct is null
  ) then
    raise exception 'discursive answer was not preserved as ungraded';
  end if;
end
$$;

reset role;
rollback;

select 'database hardening tests passed' as result;
