-- Question stable URLs (P3.1): adiciona stable_id único por (exam_id, stable_id)
-- para permitir URLs canônicas compartilháveis: /exam/{examId}/question/{stableId}
--
-- O stable_id é gerado a partir do enunciado (slug) ou position como fallback,
-- garantindo determinismo e legibilidade. Único por exame para evitar colisões.

create table if not exists public.questions_stable_id_log (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions(id) on delete cascade,
  stable_id text not null check (char_length(stable_id) between 1 and 120),
  generated_at timestamptz not null default now(),
  unique (question_id, stable_id)
);

alter table public.questions
  add column if not exists stable_id text
    check (stable_id is null or char_length(stable_id) between 1 and 120);

-- Popula stable_id para questões existentes: slug do enunciado + position
-- para garantir unicidade. Usa posição como fallback se slug colidir.
do $$
declare
  v_question record;
  v_base_slug text;
  v_final_slug text;
  v_counter integer;
begin
  for v_question in
    select id, exam_id, position, statement
    from public.questions
    where stable_id is null
  loop
    v_base_slug := lower(regexp_replace(v_question.statement, '[^a-z0-9]+', '-', 'g'));
    v_base_slug := regexp_replace(v_base_slug, '^-+|-+$', '', 'g');
    v_base_slug := substr(v_base_slug, 1, 80);
    if v_base_slug = '' then
      v_base_slug := 'q' || v_question.position::text;
    end if;

    v_final_slug := v_base_slug;
    v_counter := 1;
    while exists (
      select 1 from public.questions
      where exam_id = v_question.exam_id
        and stable_id = v_final_slug
    ) loop
      v_counter := v_counter + 1;
      v_final_slug := v_base_slug || '-' || v_counter;
    end loop;

    update public.questions
    set stable_id = v_final_slug
    where id = v_question.id;

    insert into public.questions_stable_id_log (question_id, stable_id)
    values (v_question.id, v_final_slug);
  end loop;
end;
$$;

-- Índice único para URLs canônicas
create unique index if not exists questions_exam_stable_id_key
  on public.questions (exam_id, stable_id)
  where stable_id is not null;

-- Índice para busca por stable_id (útil para deep link resolution)
create index if not exists questions_stable_id_idx
  on public.questions (stable_id);

-- Trigger para gerar stable_id automaticamente no insert
create or replace function private.generate_question_stable_id()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_base_slug text;
  v_final_slug text;
  v_counter integer;
begin
  if new.stable_id is not null then
    return new;
  end if;

  v_base_slug := lower(regexp_replace(new.statement, '[^a-z0-9]+', '-', 'g'));
  v_base_slug := regexp_replace(v_base_slug, '^-+|-+$', '', 'g');
  v_base_slug := substr(v_base_slug, 1, 80);
  if v_base_slug = '' then
    v_base_slug := 'q' || new.position::text;
  end if;

  v_final_slug := v_base_slug;
  v_counter := 1;
  while exists (
    select 1 from public.questions
    where exam_id = new.exam_id
      and stable_id = v_final_slug
  ) loop
    v_counter := v_counter + 1;
    v_final_slug := v_base_slug || '-' || v_counter;
  end loop;

  new.stable_id := v_final_slug;
  return new;
end;
$$;

drop trigger if exists generate_question_stable_id on public.questions;
create trigger generate_question_stable_id
  before insert on public.questions
  for each row execute function private.generate_question_stable_id();

-- RLS: stable_id é legível publicamente junto com a questão
-- (a policy questions_visible_exam_read já cobre)

notify pgrst, 'reload schema';