set lock_timeout = '5s';
set statement_timeout = '30s';

do $$
begin
  if exists (
    select 1
    from public.content_files
    where provider not in ('supabase_storage', 'turso')
  ) then
    raise exception
      'Unsupported legacy content provider metadata remains; migrate or remove those objects before switching providers';
  end if;
end
$$;

alter table public.content_files
  drop constraint if exists content_files_provider_check;
alter table public.content_files
  add constraint content_files_provider_check
  check (provider in ('supabase_storage', 'turso'));

drop policy if exists content_files_owner_insert on public.content_files;
create policy content_files_owner_insert on public.content_files
for insert to authenticated
with check (
  owner_id = (select auth.uid())
  and status = 'ready'
  and mime_type = 'application/json'
  and content_encoding = 'gzip'
  and compressed_bytes between 1 and 26214400
  and uncompressed_bytes between 1 and 16777216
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
  and (
    (
      provider = 'supabase_storage'
      and (
        (
          exam_version_id is null
          and object_key = (
            (select auth.uid())::text
            || '/exams/' || exam_id::text
            || '/content/' || sha256 || '.json.gz'
          )
        )
        or (
          exam_version_id is not null
          and object_key = (
            (select auth.uid())::text
            || '/exams/' || exam_id::text
            || '/versions/' || exam_version_id::text
            || '/content/' || sha256 || '.json.gz'
          )
        )
      )
    )
    or (
      provider = 'turso'
      and exam_version_id is not null
      and object_key = (
        'turso/' || (select auth.uid())::text
        || '/exams/' || exam_id::text
        || '/versions/' || exam_version_id::text
        || '/content/' || sha256 || '.json.gz'
      )
    )
  )
);

revoke insert (
  owner_id, exam_id, exam_version_id, provider, object_key, original_name,
  mime_type, content_encoding, sha256, uncompressed_bytes, compressed_bytes,
  status
) on table public.content_files from authenticated;

comment on column public.content_files.provider is
  'Package bytes are in Turso or legacy Supabase Storage; only the validated Edge Function may register new package metadata.';

notify pgrst, 'reload schema';