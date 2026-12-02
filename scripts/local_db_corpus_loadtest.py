#!/usr/bin/env python3
"""Populate or clear the local Supabase DB with corpus-based load-test rows.

Reads only normalized structured question text; never copies a source PDF.
The source corpus is unreviewed and many sources disallow redistribution, so
this script refuses non-local database endpoints and labels every row.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CORPUS = ROOT / "knowledge-base/Corpus/prova-social-corpus/datasets/normalized/auto"
LOCAL_DB_CONTAINER = "supabase_db_Prova-Social"


@dataclass(frozen=True)
class LoadProfile:
    users: int
    replicas: int
    attempts: int
    comments: int
    include_social: bool
    publish_exams: bool


PROFILES = {
    # Smaller corpus footprint while retaining enough rows for local query/load checks.
    "compact": LoadProfile(
        users=5_000, replicas=10, attempts=50_000, comments=10_000,
        include_social=True, publish_exams=True,
    ),
    # Original stress profile, available when deliberately testing a larger local DB.
    "full": LoadProfile(
        users=20_000, replicas=100, attempts=500_000, comments=100_000,
        include_social=True, publish_exams=True,
    ),
    # One unverified local copy of each corpus document, without synthetic activity.
    "corpus": LoadProfile(
        users=1, replicas=1, attempts=0, comments=0,
        include_social=False, publish_exams=False,
    ),
}


def sql_quote(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def verify_local_supabase() -> None:
    try:
        inspected = subprocess.run(
            [
                "docker",
                "inspect",
                "--format",
                "{{json .NetworkSettings.Ports}}",
                LOCAL_DB_CONTAINER,
            ],
            cwd=ROOT,
            check=True,
            capture_output=True,
            text=True,
        )
        published_ports = json.loads(inspected.stdout)
    except (OSError, subprocess.CalledProcessError, json.JSONDecodeError) as exc:
        raise SystemExit("Não consegui confirmar o Supabase local; nenhuma ação foi executada.") from exc
    bindings = published_ports.get("5432/tcp") or []
    if not any(binding.get("HostPort") == "54322" for binding in bindings):
        raise SystemExit("O container esperado não publica Postgres na porta local 54322. Recusando.")

    try:
        subprocess.run(
            ["supabase", "db", "query", "--local", "select 1 as local_connection"],
            cwd=ROOT,
            check=True,
            capture_output=True,
            text=True,
        )
    except (OSError, subprocess.CalledProcessError) as exc:
        raise SystemExit("A conexão Supabase --local falhou; nenhuma ação foi executada.") from exc


def load_corpus() -> list[dict[str, object]]:
    if not CORPUS.is_dir():
        raise SystemExit(f"Corpus não encontrado: {CORPUS}")

    documents: list[dict[str, object]] = []
    skipped = 0
    for path in sorted(CORPUS.glob("*.json")):
        try:
            document = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            skipped += 1
            continue
        metadata = document.get("metadata") or {}
        provenance = document.get("provenance") or {}
        if metadata.get("document_type") != "prova":
            continue

        questions: list[dict[str, object]] = []
        for source_question in document.get("questions") or []:
            statement_data = source_question.get("statement") or {}
            statement = statement_data.get("text")
            if not isinstance(statement, str) or not 2 <= len(statement.strip()) <= 20_000:
                skipped += 1
                continue

            alternatives = source_question.get("alternatives") or []
            option_texts = [
                str(item.get("text", "")).strip()
                for item in alternatives
                if isinstance(item, dict) and str(item.get("text", "")).strip()
            ]
            if len(option_texts) > 8:
                skipped += 1
                continue
            objective = 2 <= len(option_texts) <= 8
            warnings = source_question.get("warnings") or []
            confidence = source_question.get("confidence")
            provenance_note = (
                f"Corpus auto; conf={confidence}; options={len(option_texts)}; "
                f"warnings={'; '.join(map(str, warnings))}"
            )
            if source_question.get("asset_block_ids"):
                provenance_note += "; mídia não carregada no teste"
            questions.append(
                {
                    "position": len(questions) + 1,
                    "statement": statement.strip(),
                    "topic": str(source_question.get("topic") or "Geral")[:100],
                    "options": option_texts if objective else [],
                    "question_type": "objective" if objective else "discursive",
                    "source": provenance_note[:160],
                    "canonical_url": str(provenance.get("origin_url") or "")[:500] or None,
                }
            )

        if not questions:
            continue
        year = metadata.get("year")
        try:
            year = int(year) if year is not None and 1900 <= int(year) <= 2200 else None
        except (TypeError, ValueError):
            year = None
        title = str(metadata.get("title") or path.stem).strip()
        documents.append(
            {
                "title": title[:145],
                "category": str(metadata.get("exam_type") or "Corpus")[:80],
                "source_name": str(provenance.get("source_name") or "Corpus local")[:160],
                "source_url": str(provenance.get("origin_url") or "")[:500] or None,
                "year": year,
                "questions": questions,
            }
        )

    if not documents:
        raise SystemExit("O corpus não contém provas normalizadas com questões válidas.")
    print(
        f"Corpus selecionado: {len(documents)} provas, "
        f"{sum(len(d['questions']) for d in documents)} questões; "
        f"{skipped} itens inválidos ignorados."
    )
    return documents


def seed_sql(documents: list[dict[str, object]], profile: LoadProfile) -> str:
    payload = json.dumps(documents, ensure_ascii=False, separators=(",", ":"))
    payload_sql = sql_quote(payload) + "::jsonb"
    return f"""
begin;
set local synchronous_commit = off;
set local lock_timeout = '5s';
set local statement_timeout = '30min';

do $$
begin
  if exists (select 1 from auth.users where email like 'loadtest-corpus-%@example.invalid') then
    raise exception 'Cargas anteriores detectadas. Execute --clear antes de popular novamente.';
  end if;
  if exists (select 1 from public.exams where title like '[LOCAL LOADTEST] %') then
    raise exception 'Exames LOADTEST já existem. Execute --clear antes de popular novamente.';
  end if;
end
$$;

create temporary table _loadtest_users (
  n integer primary key,
  id uuid not null unique
) on commit drop;
insert into _loadtest_users
select n, md5('loadtest:corpus:user:' || n)::uuid
from generate_series(1, {profile.users}) n;

insert into auth.users (
  id, aud, role, email, raw_app_meta_data, raw_user_meta_data,
  email_confirmed_at, created_at, updated_at
)
select id, 'authenticated', 'authenticated',
  'loadtest-corpus-' || lpad(n::text, 6, '0') || '@example.invalid',
  '{{"provider":"email","providers":["email"]}}'::jsonb,
  jsonb_build_object('display_name', 'LOADTEST Corpus user ' || lpad(n::text, 6, '0')),
  now(), now() - ((n % 365)::text || ' days')::interval, now()
from _loadtest_users;

create temporary table _loadtest_docs (
  n integer primary key,
  replica integer not null,
  exam_id uuid not null unique,
  author_id uuid not null,
  title text not null,
  category text not null,
  source_name text not null,
  source_url text,
  exam_year integer,
  questions jsonb not null,
  question_count integer not null
) on commit drop;

with source_docs as materialized (
  select raw.ordinality::integer as base_n, d.*
  from jsonb_array_elements({payload_sql}) with ordinality as raw(item, ordinality)
  cross join lateral jsonb_to_record(raw.item) as d(
    title text, category text, source_name text, source_url text,
    year integer, questions jsonb
  )
), source_count as (
  select count(*)::integer as total from source_docs
), replicated as (
  select ((r.replica - 1) * c.total + d.base_n)::integer as n,
         r.replica, d.*
  from source_docs d
  cross join source_count c
  cross join generate_series(1, {profile.replicas}) as r(replica)
)
insert into _loadtest_docs
select r.n,
       r.replica,
       md5('loadtest:corpus:exam:' || r.n)::uuid,
       u.id,
       '[LOCAL LOADTEST] ' || left(r.title, 120) || ' [R'
         || lpad(r.replica::text, 3, '0') || '] #' || lpad(r.n::text, 6, '0'),
       coalesce(nullif(left(r.category, 80), ''), 'Corpus'),
       coalesce(nullif(left(r.source_name, 160), ''), 'Corpus local'),
       r.source_url,
       r.year,
       r.questions,
       jsonb_array_length(r.questions)
from replicated r
join _loadtest_users u on u.n = ((r.n - 1) % {profile.users}) + 1;

insert into public.exams (
  id, author_id, title, description, category, source_name, source_type,
  source_url, year, duration_minutes, status, is_public, question_count,
  created_at, updated_at
)
select d.exam_id, d.author_id, d.title,
       'LOCAL LOADTEST. Extração automática do corpus, sem revisão humana; '
       || 'sem gabarito validado ou permissão de redistribuição confirmada.',
       d.category, d.source_name, 'unverified', d.source_url, d.exam_year,
       120, {sql_quote("published" if profile.publish_exams else "draft")},
       {str(profile.publish_exams).lower()}, d.question_count,
       now() - ((d.n % 730)::text || ' days')::interval,
       now() - ((d.n % 365)::text || ' days')::interval
from _loadtest_docs d;

insert into public.questions (
  exam_id, position, topic, statement, options, question_type,
  canonical_url, source, created_at
)
select d.exam_id,
       (q.item ->> 'position')::integer,
       coalesce(nullif(q.item ->> 'topic', ''), 'Geral'),
       q.item ->> 'statement',
       q.item -> 'options',
       q.item ->> 'question_type',
       nullif(q.item ->> 'canonical_url', ''),
       left(q.item ->> 'source', 160),
       now() - ((d.n % 365)::text || ' days')::interval
from _loadtest_docs d
cross join lateral jsonb_array_elements(d.questions) q(item);

create temporary table _loadtest_versions (
  exam_id uuid primary key,
  version_id uuid not null
) on commit drop;
with inserted as (
  insert into public.exam_versions (exam_id, content_hash, description)
  select d.exam_id,
         encode(extensions.digest(
           string_agg(q.statement || coalesce(q.options::text, '') || q.question_type,
                      '' order by q.position), 'sha256'), 'hex'),
         'LOCAL LOADTEST; corpus auto-extract; no answer-key validation'
  from _loadtest_docs d
  join public.questions q on q.exam_id = d.exam_id
  group by d.exam_id
  returning exam_id, id
)
insert into _loadtest_versions select exam_id, id from inserted;
update public.exams e set current_version_id = v.version_id
from _loadtest_versions v where v.exam_id = e.id;

create temporary table _loadtest_attempts on commit drop as
select s.n,
       md5('loadtest:corpus:attempt:' || s.n)::uuid as id,
       u.id as user_id,
       d.exam_id,
       v.version_id,
       d.question_count,
       now() - ((s.n % 180)::text || ' days')::interval
         - ((s.n % 86400)::text || ' seconds')::interval as completed_at
from generate_series(1, {profile.attempts}) s(n)
join _loadtest_users u on u.n = ((s.n - 1) % {profile.users}) + 1
join _loadtest_docs d on d.n = ((s.n - 1) % (select count(*) from _loadtest_docs)) + 1
join _loadtest_versions v on v.exam_id = d.exam_id;

insert into public.attempts (
  id, user_id, exam_id, exam_version_id, duration_seconds, correct_count,
  total_count, score_percent, completed_at, created_at
)
select id, user_id, exam_id, version_id,
       900 + (n % 5400), 0, 0, 0, completed_at, completed_at
from _loadtest_attempts;

insert into public.attempt_answers (
  attempt_id, question_id, selected_index, is_correct, marked_for_review
)
select a.id, q.id,
       case when q.question_type = 'objective'
                  and jsonb_array_length(q.options) > 0
            then (a.n + q.position) % jsonb_array_length(q.options)
            else null end,
       null,
       q.position % 11 = 0
from _loadtest_attempts a
join public.questions q on q.exam_id = a.exam_id
where ((q.position - 1 - ((a.n - 1) % a.question_count) + a.question_count)
       % a.question_count) < least(4, a.question_count);

update public.exams e set attempts_count = counts.n
from (
  select exam_id, count(*)::integer as n
  from _loadtest_attempts group by exam_id
) counts
where e.id = counts.exam_id;

insert into public.favorites (user_id, exam_id, created_at)
select u.id, d.exam_id, now() - ((u.n % 365)::text || ' days')::interval
from _loadtest_users u
cross join generate_series(1, 8) as gs(slot)
join _loadtest_docs d on d.n = ((u.n * 17 + gs.slot - 1) % (select count(*) from _loadtest_docs)) + 1
where {str(profile.include_social).lower()};

with topic_rows as (
  select id, row_number() over (order by id)::integer as n,
         count(*) over ()::integer as total
  from public.topics
)
insert into public.topic_follows (user_id, topic_id)
select u.id, t.id
from _loadtest_users u
cross join generate_series(1, 4) as gs(slot)
join topic_rows t on t.n = ((u.n * 4 + gs.slot - 1) % t.total) + 1
where {str(profile.include_social).lower()};

insert into public.profile_follows (follower_id, followed_id, created_at)
select u.id, target.id, now() - ((u.n % 365)::text || ' days')::interval
from _loadtest_users u
cross join generate_series(1, 5) as gs(slot)
join _loadtest_users target on target.n = ((u.n + 1000 + gs.slot - 1) % {profile.users}) + 1
where {str(profile.include_social).lower()};

create temporary table _loadtest_collections (
  n integer primary key,
  id uuid not null unique,
  owner_id uuid not null
) on commit drop;
insert into _loadtest_collections
select n, md5('loadtest:corpus:collection:' || n)::uuid, id
from _loadtest_users;
insert into public.collections (id, owner_id, title, description, is_public, created_at)
select id, owner_id, 'LOADTEST collection ' || lpad(n::text, 6, '0'),
       'Dados sintéticos locais; coleção de carga do corpus.', n % 7 = 0,
       now() - ((n % 365)::text || ' days')::interval
from _loadtest_collections
where {str(profile.include_social).lower()};
insert into public.collection_exams (collection_id, exam_id, position, added_at)
select c.id, d.exam_id, slot,
       now() - ((c.n % 365)::text || ' days')::interval
from _loadtest_collections c
cross join generate_series(1, 10) as gs(slot)
join _loadtest_docs d on d.n = ((c.n * 13 + gs.slot - 1) % (select count(*) from _loadtest_docs)) + 1
where {str(profile.include_social).lower()};

create temporary table _loadtest_comments (
  n integer primary key,
  id uuid not null unique
) on commit drop;
insert into _loadtest_comments
select n, md5('loadtest:corpus:comment:' || n)::uuid
from generate_series(1, {profile.comments}) n;

insert into public.question_comments (id, question_id, author_id, body, status, created_at)
select c.id, q.id, u.id,
       'LOADTEST corpus: interação local #' || c.n || '; não é conteúdo real.',
       'visible', now() - ((c.n % 365)::text || ' days')::interval
from _loadtest_comments c
join _loadtest_users u on u.n = ((c.n - 1) % {profile.users}) + 1
join _loadtest_docs d on d.n = ((c.n - 1) % (select count(*) from _loadtest_docs)) + 1
join public.questions q on q.exam_id = d.exam_id
  and q.position = ((c.n - 1) % d.question_count) + 1;

insert into public.comment_votes (comment_id, user_id, created_at)
select c.id, u.id, now() - ((c.n % 365)::text || ' days')::interval
from _loadtest_comments c
cross join generate_series(1, 4) as gs(slot)
join _loadtest_users u on u.n = ((c.n * 17 + gs.slot - 1) % {profile.users}) + 1;

insert into public.question_reports (
  comment_id, reporter_id, reason, details, status, created_at
)
select c.id, u.id,
       (array['spam','off_topic','misinformation','other'])[(c.n % 4) + 1],
       'LOADTEST corpus report #' || c.n,
       'open', now() - ((c.n % 180)::text || ' days')::interval
from _loadtest_comments c
join _loadtest_users u on u.n = ((c.n * 31) % {profile.users}) + 1
where c.n <= {profile.comments // 10};

analyze public.profiles;
analyze public.exams;
analyze public.questions;
analyze public.exam_versions;
analyze public.attempts;
analyze public.attempt_answers;
analyze public.favorites;
analyze public.topic_follows;
analyze public.profile_follows;
analyze public.collections;
analyze public.collection_exams;
analyze public.question_comments;
analyze public.comment_votes;
analyze public.question_reports;
commit;

select 'LOADTEST corpus completed' as result,
       (select count(*) from public.profiles p join auth.users u on u.id=p.id
        where u.email like 'loadtest-corpus-%@example.invalid') as profiles,
       (select count(*) from public.exams where title like '[LOCAL LOADTEST] %') as exams,
       (select count(*) from public.questions q join public.exams e on e.id=q.exam_id
        where e.title like '[LOCAL LOADTEST] %') as questions,
       (select count(*) from public.attempts a join public.exams e on e.id=a.exam_id
        where e.title like '[LOCAL LOADTEST] %') as attempts,
       (select count(*) from public.attempt_answers aa join public.attempts a on a.id=aa.attempt_id
        join public.exams e on e.id=a.exam_id where e.title like '[LOCAL LOADTEST] %') as answers,
       pg_size_pretty(pg_database_size(current_database())) as database_size;
"""


def clear_sql() -> str:
    return """
begin;
set local lock_timeout = '5s';
set local statement_timeout = '30min';
-- Delete the two largest relations in bulk before auth.users cascades.
delete from public.attempt_answers aa
using public.attempts a, auth.users u
where aa.attempt_id = a.id and a.user_id = u.id
  and u.email like 'loadtest-corpus-%@example.invalid';
delete from public.attempts a
using auth.users u
where a.user_id = u.id and u.email like 'loadtest-corpus-%@example.invalid';
delete from public.question_reports where details like 'LOADTEST corpus report #%';
delete from public.question_comments where body like 'LOADTEST corpus:%';
delete from auth.users where email like 'loadtest-corpus-%@example.invalid';
analyze public.profiles;
analyze public.exams;
analyze public.questions;
analyze public.attempts;
analyze public.attempt_answers;
commit;
vacuum (full, analyze) public.attempt_answers;
vacuum (full, analyze) public.attempts;
vacuum (full, analyze) public.questions;
vacuum (full, analyze) public.comment_votes;
vacuum (full, analyze) public.collection_exams;
vacuum (full, analyze) public.question_comments;
vacuum (full, analyze) public.question_reports;
vacuum (full, analyze) public.favorites;
vacuum (full, analyze) public.profile_follows;
vacuum (full, analyze) public.topic_follows;
vacuum (full, analyze) public.exams;
vacuum (full, analyze) public.exam_versions;
vacuum (full, analyze) public.collections;
vacuum (full, analyze) public.profiles;
vacuum (full, analyze) auth.users;
select 'LOADTEST corpus cleared' as result,
       (select count(*) from auth.users where email like 'loadtest-corpus-%@example.invalid') as remaining_seed_users,
       pg_size_pretty(pg_database_size(current_database())) as database_size;
"""


def run_sql(sql: str) -> None:
    try:
        subprocess.run(
            [
                "docker", "exec", "-i", LOCAL_DB_CONTAINER,
                "psql", "-U", "postgres", "-d", "postgres",
                "-v", "ON_ERROR_STOP=1",
            ],
            cwd=ROOT,
            input=sql,
            text=True,
            check=True,
        )
    except FileNotFoundError as exc:
        raise SystemExit("Docker CLI não encontrado.") from exc
    except subprocess.CalledProcessError as exc:
        raise SystemExit(f"A carga local falhou (código {exc.returncode}); a transação foi revertida.") from exc


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--clear", action="store_true", help="Remove somente registros marcados LOADTEST deste script.")
    parser.add_argument("--dry-run", action="store_true", help="Valida endpoint/corpus e mostra o volume sem gravar.")
    parser.add_argument(
        "--profile", choices=PROFILES, default="compact",
        help=(
            "compact (padrão): 10 réplicas/50 mil tentativas; "
            "full: 100 réplicas/500 mil tentativas; "
            "corpus: uma cópia local sem tentativas ou atividade social."
        ),
    )
    args = parser.parse_args()

    verify_local_supabase()
    if args.clear:
        if args.dry_run:
            print("Supabase local confirmado; a limpeza não foi executada (dry-run).")
            return
        run_sql(clear_sql())
        return

    documents = load_corpus()
    profile = PROFILES[args.profile]
    free_bytes = shutil.disk_usage(ROOT).free
    if free_bytes < 5 * 1024**3:
        raise SystemExit("Menos de 5 GiB livres; carga recusada para preservar o ambiente local.")
    if args.dry_run:
        users_label = "usuário" if profile.users == 1 else "usuários"
        replicas_label = "réplica" if profile.replicas == 1 else "réplicas"
        print(
            f"Perfil {args.profile}: criaria {profile.users:,} {users_label}, "
            f"{len(documents) * profile.replicas:,} provas "
            f"({profile.replicas} {replicas_label} do corpus), "
            f"{sum(len(d['questions']) for d in documents) * profile.replicas:,} questões, "
            f"{profile.attempts:,} tentativas e {profile.comments:,} comentários; "
            f"atividade social {'habilitada' if profile.include_social else 'desabilitada'}; "
            f"provas {'publicadas' if profile.publish_exams else 'privadas como rascunho'}."
        )
        return
    run_sql(seed_sql(documents, profile))


if __name__ == "__main__":
    main()
