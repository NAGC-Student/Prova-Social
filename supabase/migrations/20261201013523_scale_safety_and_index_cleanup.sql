set lock_timeout = '5s';
set statement_timeout = '30s';

revoke all on function public.submit_exam_attempt(uuid, jsonb, uuid[], integer)
  from public, anon, authenticated;
grant execute on function public.submit_exam_attempt(uuid, jsonb, uuid[], integer)
  to authenticated;

revoke all on function public.submit_exam_attempt(uuid, jsonb, uuid[], integer, uuid)
  from public, anon, authenticated;
grant execute on function public.submit_exam_attempt(uuid, jsonb, uuid[], integer, uuid)
  to authenticated;

create or replace function public.publish_exam(
  p_title text,
  p_category text,
  p_source text,
  p_source_type text,
  p_year integer,
  p_duration_minutes integer,
  p_questions jsonb
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_user uuid := auth.uid();
  v_exam_id uuid;
  v_item jsonb;
  v_question_id uuid;
  v_position integer := 0;
  v_question_type text;
  v_correct integer;
  v_content_hash text;
  v_version_id uuid;
begin
  if v_user is null then
    raise exception 'authentication required';
  end if;
  if p_title is null or char_length(trim(p_title)) not between 3 and 180
     or p_category is null or char_length(trim(p_category)) not between 2 and 80
     or p_source is null or char_length(trim(p_source)) not between 2 and 160
     or p_source_type is null
     or p_source_type not in ('official', 'community', 'unverified')
     or (p_year is not null and p_year not between 1900 and 2200)
     or p_duration_minutes is null
     or p_duration_minutes not between 1 and 1440 then
    raise exception 'invalid exam metadata' using errcode = '22023';
  end if;
  if coalesce(jsonb_typeof(p_questions), 'null') <> 'array'
     or jsonb_array_length(p_questions) = 0
     or jsonb_array_length(p_questions) > 300 then
    raise exception 'invalid question list' using errcode = '22023';
  end if;

  insert into public.exams (
    author_id, title, description, category, source_name, source_type,
    year, duration_minutes, status, is_public, question_count
  ) values (
    v_user, trim(p_title), 'Prova revisada e publicada pela comunidade.',
    trim(p_category), trim(p_source), p_source_type, p_year,
    p_duration_minutes, 'draft', false, jsonb_array_length(p_questions)
  ) returning id into v_exam_id;

  for v_item in select value from jsonb_array_elements(p_questions)
  loop
    v_position := v_position + 1;
    if coalesce(jsonb_typeof(v_item), 'null') <> 'object'
       or exists (
         select 1 from jsonb_object_keys(v_item) as field_name
         where field_name not in (
           'statement', 'topic', 'options', 'correct_index', 'question_type',
           'explanation', 'expected_answer', 'rubric', 'canonical_url', 'source'
         )
       ) then
      raise exception 'invalid question fields at position %', v_position
        using errcode = '22023';
    end if;

    v_question_type := coalesce(nullif(trim(v_item ->> 'question_type'), ''), 'objective');
    if v_question_type not in ('objective', 'discursive') then
      raise exception 'invalid question type at position %', v_position
        using errcode = '22023';
    end if;
    if nullif(trim(v_item ->> 'statement'), '') is null
       or char_length(trim(v_item ->> 'statement')) > 20000 then
      raise exception 'invalid question statement at position %', v_position
        using errcode = '22023';
    end if;

    if v_question_type = 'objective' then
      if coalesce(v_item ->> 'correct_index', '') !~ '^(0|[1-7])$' then
        raise exception 'objective question at position % requires correct_index', v_position
          using errcode = '22023';
      end if;
      v_correct := (v_item ->> 'correct_index')::integer;
      if v_correct is null then
        raise exception 'objective question at position % requires correct_index', v_position
          using errcode = '22023';
      end if;
      if coalesce(jsonb_typeof(v_item -> 'options'), 'null') <> 'array'
         or jsonb_array_length(v_item -> 'options') < 2
         or v_correct < 0
         or v_correct >= jsonb_array_length(v_item -> 'options') then
        raise exception 'invalid objective question at position %', v_position
          using errcode = '22023';
      end if;
    else
      v_correct := null;
      if coalesce(jsonb_typeof(v_item -> 'options'), 'null') <> 'array' then
        raise exception 'discursive question at position % must have options array', v_position
          using errcode = '22023';
      end if;
    end if;

    insert into public.questions (
      exam_id, position, topic, statement, options,
      question_type, explanation, expected_answer, rubric,
      canonical_url, source, version
    ) values (
      v_exam_id,
      v_position,
      coalesce(nullif(trim(v_item ->> 'topic'), ''), 'Geral'),
      trim(v_item ->> 'statement'),
      v_item -> 'options',
      v_question_type,
      nullif(trim(v_item ->> 'explanation'), ''),
      nullif(trim(v_item ->> 'expected_answer'), ''),
      nullif(trim(v_item ->> 'rubric'), ''),
      nullif(trim(v_item ->> 'canonical_url'), ''),
      nullif(trim(v_item ->> 'source'), ''),
      1
    ) returning id into v_question_id;

    if v_question_type = 'objective' and v_correct is not null then
      insert into private.question_keys (question_id, correct_index)
        values (v_question_id, v_correct);
    end if;
  end loop;

  select encode(
    extensions.digest(
      string_agg(q.content_hash, '' order by q.position), 'sha256'
    ), 'hex'
  ) into v_content_hash
  from (
    select q.position,
      encode(
        extensions.digest(
          q.statement || coalesce(q.options::text, '')
            || coalesce(k.correct_index::text, '') || q.question_type,
          'sha256'
        ), 'hex'
      ) as content_hash
    from public.questions q
    left join private.question_keys k on k.question_id = q.id
    where q.exam_id = v_exam_id
  ) q;

  insert into public.exam_versions (exam_id, content_hash, description)
    values (v_exam_id, v_content_hash, 'Versão inicial publicada')
    returning id into v_version_id;

  update public.exams
  set status = 'published', is_public = true, updated_at = now(),
      current_version_id = v_version_id
  where id = v_exam_id;

  return v_exam_id;
end;
$$;

alter table public.attempt_answers
  alter column is_correct drop not null;

alter table public.questions
  drop constraint if exists questions_options_check;
alter table public.questions
  add constraint questions_options_by_type_check
  check (
    jsonb_typeof(options) = 'array'
    and (
      (question_type = 'objective' and jsonb_array_length(options) between 2 and 8)
      or (question_type = 'discursive' and jsonb_array_length(options) between 0 and 8)
    )
  );

alter table public.attempts
  add constraint attempts_total_count_nonnegative_check
  check (total_count >= 0) not valid;
alter table public.attempts
  drop constraint if exists attempts_total_count_check;
alter table public.attempts
  validate constraint attempts_total_count_nonnegative_check;

create or replace function public.submit_exam_attempt(
  p_exam_id uuid,
  p_answers jsonb,
  p_review_question_ids uuid[] default '{}',
  p_duration_seconds integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_user uuid := auth.uid();
  v_attempt_id uuid;
  v_total integer;
  v_correct integer;
  v_review jsonb;
  v_exam_version_id uuid;
begin
  if not exists (
    select 1 from public.exams
    where id = p_exam_id and status = 'published' and is_public
  ) then
    raise exception 'exam unavailable';
  end if;
  if jsonb_typeof(coalesce(p_answers, '{}'::jsonb)) <> 'object' then
    raise exception 'invalid answers';
  end if;

  select current_version_id into v_exam_version_id
  from public.exams where id = p_exam_id;

  select
    count(*) filter (where q.question_type = 'objective'),
    count(*) filter (
      where q.question_type = 'objective'
        and (p_answers ->> q.id::text) is not null
        and (p_answers ->> q.id::text)::integer = k.correct_index
    )
  into v_total, v_correct
  from public.questions q
  left join private.question_keys k on k.question_id = q.id
  where q.exam_id = p_exam_id;

  select jsonb_agg(
    jsonb_build_object(
      'question_id', q.id,
      'position', q.position,
      'selected_index', case when (p_answers ->> q.id::text) is null
        then null else (p_answers ->> q.id::text)::integer end,
      'correct_index', k.correct_index,
      'is_correct',
        case
          when q.question_type = 'discursive' then null
          when (p_answers ->> q.id::text) is null then false
          else (p_answers ->> q.id::text)::integer = k.correct_index
        end,
      'question_type', q.question_type
    ) order by q.position
  ) into v_review
  from public.questions q
  left join private.question_keys k on k.question_id = q.id
  where q.exam_id = p_exam_id;

  if v_user is not null then
    insert into public.attempts (
      user_id, exam_id, exam_version_id, duration_seconds, correct_count, total_count,
      score_percent, completed_at
    ) values (
      v_user, p_exam_id, v_exam_version_id, greatest(p_duration_seconds, 0),
      v_correct, v_total,
      round(v_correct::numeric * 100 / greatest(v_total, 1))::integer, now()
    ) returning id into v_attempt_id;

    insert into public.attempt_answers (
      attempt_id, question_id, selected_index, is_correct, marked_for_review
    )
    select
      v_attempt_id,
      q.id,
      case when (p_answers ->> q.id::text) is null
        then null else (p_answers ->> q.id::text)::integer end,
      case
        when q.question_type = 'discursive' then null
        when (p_answers ->> q.id::text) is null then false
        else (p_answers ->> q.id::text)::integer = k.correct_index
      end,
      q.id = any(coalesce(p_review_question_ids, '{}'::uuid[]))
    from public.questions q
    left join private.question_keys k on k.question_id = q.id
    where q.exam_id = p_exam_id;

    update public.exams set attempts_count = attempts_count + 1
      where id = p_exam_id;
  end if;

  return jsonb_build_object(
    'attempt_id', v_attempt_id,
    'total', v_total,
    'correct', v_correct,
    'score_percent', round(v_correct::numeric * 100 / greatest(v_total, 1)),
    'review', coalesce(v_review, '[]'::jsonb)
  );
end;
$$;

alter function public.submit_exam_attempt(uuid, jsonb, uuid[], integer)
  owner to postgres;

create schema if not exists private;
create or replace function private.is_moderator()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select exists (
    select 1
    from public.user_roles ur
    where ur.user_id = auth.uid()
      and ur.role = 'moderator'
  )
$$;
alter function private.is_moderator() owner to postgres;
revoke all on function private.is_moderator() from public, anon, authenticated;
grant usage on schema private to authenticated;
grant execute on function private.is_moderator() to authenticated;

drop policy if exists user_roles_self_read on public.user_roles;
drop policy if exists user_roles_moderator_read on public.user_roles;
create policy user_roles_authenticated_read on public.user_roles
  for select to authenticated using (
    user_id = (select auth.uid()) or (select private.is_moderator())
  );

drop policy if exists question_comments_public_read on public.question_comments;
drop policy if exists question_comments_author_read on public.question_comments;
drop policy if exists question_comments_moderator_read on public.question_comments;
create policy question_comments_public_read on public.question_comments
  for select to anon using (
    status = 'visible' and exists (
      select 1 from public.questions q
      join public.exams e on e.id = q.exam_id
      where q.id = question_comments.question_id
        and e.status = 'published' and e.is_public
    )
  );
create policy question_comments_authenticated_read on public.question_comments
  for select to authenticated using (
    (
      status = 'visible' and exists (
        select 1 from public.questions q
        join public.exams e on e.id = q.exam_id
        where q.id = question_comments.question_id
          and e.status = 'published' and e.is_public
      )
    )
    or author_id = (select auth.uid())
    or (select private.is_moderator())
  );

drop policy if exists question_comments_owner_update on public.question_comments;
drop policy if exists question_comments_moderator_update on public.question_comments;
create policy question_comments_authenticated_update
  on public.question_comments
  for update to authenticated using (
    author_id = (select auth.uid())
    or (select private.is_moderator())
  ) with check (
    (
      author_id = (select auth.uid())
      and status in ('visible', 'deleted')
      and moderated_by is null
      and moderated_at is null
    )
    or (
      (select private.is_moderator())
      and status in ('hidden', 'deleted')
      and moderated_by = (select auth.uid())
      and moderated_at is not null
    )
  );

drop policy if exists question_reports_reporter_read on public.question_reports;
drop policy if exists question_reports_moderator_read on public.question_reports;
create policy question_reports_authenticated_read on public.question_reports
  for select to authenticated using (
    reporter_id = (select auth.uid())
    or (select private.is_moderator())
  );

drop policy if exists question_reports_moderator_update on public.question_reports;
create policy question_reports_moderator_update on public.question_reports
  for update to authenticated using (
    (select private.is_moderator())
  ) with check (
    (select private.is_moderator())
    and status in ('reviewed', 'dismissed', 'actioned')
    and reviewed_by = (select auth.uid())
    and reviewed_at is not null
  );

drop function public.is_moderator(uuid);

drop policy if exists favorites_owner_delete on public.favorites;
drop policy if exists favorites_owner_insert on public.favorites;
drop policy if exists favorites_owner_all_read on public.favorites;

drop policy if exists questions_accessible_exam_read on public.questions;
drop policy if exists questions_exam_owner_insert on public.questions;
drop policy if exists questions_exam_owner_update on public.questions;
drop policy if exists questions_exam_owner_delete on public.questions;

drop index if exists public.attempt_answers_attempt_question_uidx;
drop index if exists public.attempt_answers_attempt_idx;
drop index if exists public.exam_versions_exam_id_idx;
drop index if exists public.exams_feed_idx;
drop index if exists public.questions_exam_position_idx;

create index if not exists question_comments_moderated_by_idx
  on public.question_comments(moderated_by);
create index if not exists question_reports_reporter_id_idx
  on public.question_reports(reporter_id);
create index if not exists question_reports_reviewed_by_idx
  on public.question_reports(reviewed_by);
create index if not exists user_roles_granted_by_idx
  on public.user_roles(granted_by);

notify pgrst, 'reload schema';