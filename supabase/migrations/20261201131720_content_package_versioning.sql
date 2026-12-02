set lock_timeout = '5s';
set statement_timeout = '30s';

alter table public.content_files
  add column if not exists exam_version_id uuid
    references public.exam_versions(id) on delete cascade;

create index if not exists content_files_exam_version_ready_idx
  on public.content_files (exam_id, exam_version_id, created_at desc)
  where status = 'ready';

drop policy if exists content_files_owner_insert on public.content_files;
create policy content_files_owner_insert on public.content_files
for insert to authenticated
with check (
  owner_id = (select auth.uid())
  and exists (
    select 1 from public.exams e
    where e.id = exam_id and e.author_id = (select auth.uid())
  )
  and (
    exam_version_id is null
    or exists (
      select 1 from public.exam_versions v
      where v.id = exam_version_id and v.exam_id = content_files.exam_id
    )
  )
);

comment on column public.content_files.exam_version_id is
  'Versão imutável da prova contida no pacote; NULL identifica pacote legado.';
