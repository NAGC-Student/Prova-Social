-- Busca pública real para provas. Índice e RPC compartilham o mesmo vetor;
-- os filtros são aplicados no servidor antes da paginação.
alter table public.exams
  add column if not exists search_vector tsvector
  generated always as (
    setweight(to_tsvector('portuguese', coalesce(title, '')), 'A') ||
    setweight(to_tsvector('portuguese', coalesce(category, '') || ' ' ||
      coalesce(board, '') || ' ' || coalesce(institution, '') || ' ' ||
      coalesce(instance, '') || ' ' || coalesce(source_name, '')), 'B') ||
    setweight(to_tsvector('portuguese', coalesce(description, '')), 'C')
  ) stored;

create index if not exists exams_search_vector_idx
  on public.exams using gin (search_vector);
create index if not exists exams_public_search_sort_idx
  on public.exams (created_at desc, id)
  where status = 'published' and is_public;
create index if not exists questions_search_text_idx
  on public.questions using gin (
    to_tsvector('portuguese', coalesce(topic, '') || ' ' || coalesce(statement, ''))
  );

-- Postgres applies column grants to invoker RPCs even when table SELECT is
-- already granted; this derived vector contains only public exam metadata.
grant select (search_vector) on table public.exams to anon, authenticated;

create or replace function public.search_exams(
  p_query text,
  p_category text default null,
  p_year integer default null,
  p_board text default null,
  p_source_type text default null,
  p_disciplina text default null,
  p_institution text default null,
  p_instance text default null,
  p_author text default null,
  p_limit integer default 20,
  p_offset integer default 0
)
returns table (
  id uuid,
  title text,
  description text,
  category text,
  source_name text,
  source_type text,
  year integer,
  board text,
  institution text,
  instance text,
  duration_minutes integer,
  attempts_count integer,
  created_at timestamptz,
  author_display_name text,
  rank real
)
language sql
stable
security invoker
set search_path = pg_catalog, public
as $$
  with input as (
    select nullif(btrim(p_query), '') as query_text,
           plainto_tsquery('portuguese', coalesce(nullif(btrim(p_query), ''), '')) as ts_query
  ), ranked as (
    select e.id, e.title, e.description, e.category, e.source_name,
           e.source_type, e.year, e.board, e.institution, e.instance,
           e.duration_minutes, e.attempts_count, e.created_at,
           p.display_name as author_display_name,
           (
             case when lower(e.title) = lower(i.query_text) then 2.0 else 0.0 end +
             ts_rank_cd(e.search_vector, i.ts_query) +
             coalesce((
               select max(ts_rank_cd(
                 to_tsvector('portuguese', coalesce(q.topic, '') || ' ' || coalesce(q.statement, '')),
                 i.ts_query
               ))
               from public.questions q
               where q.exam_id = e.id
                 and to_tsvector('portuguese', coalesce(q.topic, '') || ' ' || coalesce(q.statement, '')) @@ i.ts_query
             ), 0.0) * 0.35
           )::real as score
    from public.exams e
    join public.profiles p on p.id = e.author_id
    cross join input i
    where e.status = 'published' and e.is_public
      and i.query_text is not null
      and (
        e.search_vector @@ i.ts_query
        or position(lower(i.query_text) in lower(e.title || ' ' || e.description || ' ' || e.source_name)) > 0
        or exists (
          select 1 from public.questions q
          where q.exam_id = e.id
            and (
              to_tsvector('portuguese', coalesce(q.topic, '') || ' ' || coalesce(q.statement, '')) @@ i.ts_query
              or position(lower(i.query_text) in lower(q.topic || ' ' || q.statement)) > 0
            )
        )
      )
      and (nullif(btrim(p_category), '') is null or lower(e.category) = lower(btrim(p_category)))
      and (p_year is null or e.year = p_year)
      and (nullif(btrim(p_board), '') is null or lower(coalesce(e.board, '')) = lower(btrim(p_board)))
      and (nullif(btrim(p_source_type), '') is null or e.source_type = p_source_type)
      and (nullif(btrim(p_institution), '') is null or lower(coalesce(e.institution, '')) = lower(btrim(p_institution)))
      and (nullif(btrim(p_instance), '') is null or lower(coalesce(e.instance, '')) = lower(btrim(p_instance)))
      and (nullif(btrim(p_author), '') is null or position(lower(btrim(p_author)) in lower(p.display_name)) > 0)
      and (nullif(btrim(p_disciplina), '') is null or exists (
        select 1 from public.questions q
        where q.exam_id = e.id and lower(q.topic) = lower(btrim(p_disciplina))
      ))
  )
  select r.id, r.title, r.description, r.category, r.source_name,
         r.source_type, r.year, r.board, r.institution, r.instance,
         r.duration_minutes, r.attempts_count, r.created_at,
         r.author_display_name, r.score
  from ranked r
  order by r.score desc, r.created_at desc, r.id
  limit least(greatest(coalesce(p_limit, 20), 1), 50)
  offset least(greatest(coalesce(p_offset, 0), 0), 10000);
$$;

revoke all on function public.search_exams(text, text, integer, text, text, text, text, text, text, integer, integer)
  from public;
grant execute on function public.search_exams(text, text, integer, text, text, text, text, text, text, integer, integer)
  to anon, authenticated;

notify pgrst, 'reload schema';
