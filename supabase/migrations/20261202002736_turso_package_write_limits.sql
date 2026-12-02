set lock_timeout = '5s';
set statement_timeout = '30s';

create table if not exists private.turso_upload_limits (
  singleton boolean primary key default true check (singleton),
  max_user_packages_per_month integer not null default 40
    check (max_user_packages_per_month > 0),
  max_user_bytes_per_month bigint not null default 67108864
    check (max_user_bytes_per_month > 0),
  max_project_packages bigint not null default 100000
    check (max_project_packages > 0),
  max_project_bytes bigint not null default 1073741824
    check (max_project_bytes > 0),
  max_uploads_per_minute integer not null default 10
    check (max_uploads_per_minute > 0),
  updated_at timestamptz not null default now()
);

insert into private.turso_upload_limits (singleton)
values (true)
on conflict (singleton) do nothing;

create table if not exists private.turso_global_package_usage (
  singleton boolean primary key default true check (singleton),
  package_count bigint not null default 0 check (package_count >= 0),
  compressed_bytes bigint not null default 0 check (compressed_bytes >= 0),
  updated_at timestamptz not null default now()
);

insert into private.turso_global_package_usage (
  singleton, package_count, compressed_bytes
)
select true, count(*), coalesce(sum(compressed_bytes), 0)
from public.content_files
where provider = 'turso'
on conflict (singleton) do nothing;

create table if not exists private.turso_owner_package_usage (
  owner_id uuid primary key,
  usage_month date not null,
  package_count integer not null default 0 check (package_count >= 0),
  compressed_bytes bigint not null default 0 check (compressed_bytes >= 0),
  updated_at timestamptz not null default now()
);

insert into private.turso_owner_package_usage (
  owner_id, usage_month, package_count, compressed_bytes
)
select
  owner_id,
  date_trunc('month', now() at time zone 'UTC')::date,
  count(*)::integer,
  coalesce(sum(compressed_bytes), 0)
from public.content_files
where provider = 'turso'
  and created_at >= date_trunc('month', now() at time zone 'UTC')
group by owner_id
on conflict (owner_id) do nothing;

create table if not exists private.turso_upload_rate_limit (
  user_id uuid primary key,
  window_started_at timestamptz not null,
  request_count integer not null check (request_count > 0),
  updated_at timestamptz not null default now()
);

alter table private.turso_upload_limits enable row level security;
alter table private.turso_global_package_usage enable row level security;
alter table private.turso_owner_package_usage enable row level security;
alter table private.turso_upload_rate_limit enable row level security;

revoke all on table private.turso_upload_limits,
  private.turso_global_package_usage,
  private.turso_owner_package_usage,
  private.turso_upload_rate_limit
  from public, anon, authenticated, service_role;

do $$
begin
  if exists (
    select 1
    from public.content_files
    where provider = 'turso'
      and exam_version_id is null
  ) then
    raise exception
      'Turso package metadata without an exam version must be reconciled before enabling immutable package slots';
  end if;

  if exists (
    select 1
    from public.content_files
    where provider = 'turso'
      and exam_version_id is not null
    group by owner_id, exam_id, exam_version_id, original_name
    having count(*) > 1
  ) then
    raise exception
      'Duplicate Turso package slots must be reconciled before enabling immutable package slots';
  end if;
end
$$;

create unique index if not exists content_files_turso_version_slot_uidx
  on public.content_files (owner_id, exam_id, exam_version_id, original_name)
  where provider = 'turso' and exam_version_id is not null;

alter table public.content_files
  drop constraint if exists content_files_turso_package_size_check;
alter table public.content_files
  add constraint content_files_turso_package_size_check
  check (
    provider <> 'turso'
    or (
      exam_version_id is not null
      and mime_type = 'application/json'
      and content_encoding = 'gzip'
      and compressed_bytes between 18 and 4194304
      and uncompressed_bytes between 1 and 16777216
    )
  );

create or replace function public.consume_turso_package_upload_rate_limit()
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = pg_catalog, auth, private
as $$
declare
  v_user_id uuid := auth.uid();
  v_now timestamptz := clock_timestamp();
  v_window_started_at timestamptz;
  v_max_requests integer;
begin
  if v_user_id is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;

  select max_uploads_per_minute into v_max_requests
  from private.turso_upload_limits
  where singleton = true;

  if v_max_requests is null then
    raise exception 'upload limits are not configured'
      using errcode = '55000';
  end if;

  insert into private.turso_upload_rate_limit as current_limit (
    user_id, window_started_at, request_count
  ) values (
    v_user_id, v_now, 1
  )
  on conflict (user_id) do update
  set window_started_at = case
        when current_limit.window_started_at <= v_now - interval '1 minute'
          then v_now
        else current_limit.window_started_at
      end,
      request_count = case
        when current_limit.window_started_at <= v_now - interval '1 minute'
          then 1
        else current_limit.request_count + 1
      end,
      updated_at = v_now
  where current_limit.window_started_at <= v_now - interval '1 minute'
     or current_limit.request_count < v_max_requests
  returning window_started_at into v_window_started_at;

  if found then
    return query select true, 0;
    return;
  end if;

  select window_started_at into v_window_started_at
  from private.turso_upload_rate_limit
  where user_id = v_user_id;

  return query
  select
    false,
    greatest(
      1,
      ceil(extract(epoch from (
        v_window_started_at + interval '1 minute' - v_now
      )))::integer
    );
end;
$$;

create or replace function public.reserve_turso_package_upload(
  p_owner_id uuid,
  p_exam_id uuid,
  p_exam_version_id uuid,
  p_original_name text,
  p_sha256 text,
  p_compressed_bytes bigint,
  p_uncompressed_bytes bigint
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, private
as $$
declare
  v_now timestamptz := clock_timestamp();
  v_month date;
  v_limits private.turso_upload_limits%rowtype;
  v_global private.turso_global_package_usage%rowtype;
  v_owner private.turso_owner_package_usage%rowtype;
  v_existing public.content_files%rowtype;
  v_file public.content_files%rowtype;
  v_object_key text;
  v_retry_seconds integer;
begin
  if p_owner_id is null
     or p_exam_id is null
     or p_exam_version_id is null
     or p_original_name not in ('questions.json.gz', 'manifest.json.gz')
     or p_sha256 is null
     or p_sha256 !~ '^[a-f0-9]{64}$'
     or p_compressed_bytes not between 18 and 4194304
     or p_uncompressed_bytes not between 1 and 16777216 then
    raise exception 'invalid package metadata' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.exams
    where id = p_exam_id and author_id = p_owner_id
  ) then
    return jsonb_build_object('result', 'forbidden', 'code', 'exam_not_owned');
  end if;

  if not exists (
    select 1 from public.exam_versions
    where id = p_exam_version_id and exam_id = p_exam_id
  ) then
    return jsonb_build_object(
      'result', 'forbidden',
      'code', 'exam_version_not_owned'
    );
  end if;

  select * into v_limits
  from private.turso_upload_limits
  where singleton = true;
  if not found then
    raise exception 'upload limits are not configured'
      using errcode = '55000';
  end if;

  select * into v_global
  from private.turso_global_package_usage
  where singleton = true
  for update;
  if not found then
    raise exception 'global package usage is not initialized'
      using errcode = '55000';
  end if;

  v_month := date_trunc('month', v_now at time zone 'UTC')::date;
  insert into private.turso_owner_package_usage (
    owner_id, usage_month, package_count, compressed_bytes
  ) values (
    p_owner_id, v_month, 0, 0
  )
  on conflict (owner_id) do update
  set usage_month = excluded.usage_month,
      package_count = 0,
      compressed_bytes = 0,
      updated_at = v_now
  where private.turso_owner_package_usage.usage_month < excluded.usage_month;

  select * into v_owner
  from private.turso_owner_package_usage
  where owner_id = p_owner_id
  for update;

  select * into v_existing
  from public.content_files
  where provider = 'turso'
    and owner_id = p_owner_id
    and exam_id = p_exam_id
    and exam_version_id = p_exam_version_id
    and original_name = p_original_name
  for update;

  if found then
    if v_existing.sha256 <> p_sha256
       or v_existing.compressed_bytes <> p_compressed_bytes
       or v_existing.uncompressed_bytes <> p_uncompressed_bytes
       or v_existing.status not in ('pending', 'ready') then
      return jsonb_build_object(
        'result', 'conflict',
        'code', 'package_version_immutable'
      );
    end if;
    return jsonb_build_object(
      'result', 'existing',
      'file', to_jsonb(v_existing)
    );
  end if;

  if exists (
    select 1 from public.content_files
    where owner_id = p_owner_id
      and sha256 = p_sha256
  ) then
    return jsonb_build_object(
      'result', 'conflict',
      'code', 'package_hash_already_registered'
    );
  end if;

  if v_owner.package_count >= v_limits.max_user_packages_per_month
     or v_owner.compressed_bytes + p_compressed_bytes
       > v_limits.max_user_bytes_per_month then
    v_retry_seconds := greatest(
      1,
      ceil(extract(epoch from (
        ((v_month + interval '1 month')::timestamp at time zone 'UTC') - v_now
      )))::integer
    );
    return jsonb_build_object(
      'result', 'quota_exceeded',
      'scope', 'owner_monthly',
      'retry_after_seconds', v_retry_seconds
    );
  end if;

  if v_global.package_count >= v_limits.max_project_packages
     or v_global.compressed_bytes + p_compressed_bytes
       > v_limits.max_project_bytes then
    return jsonb_build_object('result', 'capacity_reached', 'scope', 'project');
  end if;

  v_object_key := 'turso/' || p_owner_id::text
    || '/exams/' || p_exam_id::text
    || '/versions/' || p_exam_version_id::text
    || '/content/' || p_sha256 || '.json.gz';

  insert into public.content_files (
    owner_id, exam_id, exam_version_id, provider, object_key,
    original_name, mime_type, content_encoding, sha256,
    uncompressed_bytes, compressed_bytes, status
  ) values (
    p_owner_id, p_exam_id, p_exam_version_id, 'turso', v_object_key,
    p_original_name, 'application/json', 'gzip', p_sha256,
    p_uncompressed_bytes, p_compressed_bytes, 'pending'
  )
  returning * into v_file;

  update private.turso_global_package_usage
  set package_count = package_count + 1,
      compressed_bytes = compressed_bytes + p_compressed_bytes,
      updated_at = v_now
  where singleton = true;

  update private.turso_owner_package_usage
  set package_count = package_count + 1,
      compressed_bytes = compressed_bytes + p_compressed_bytes,
      updated_at = v_now
  where owner_id = p_owner_id;

  return jsonb_build_object('result', 'reserved', 'file', to_jsonb(v_file));
end;
$$;

alter function public.consume_turso_package_upload_rate_limit() owner to postgres;
revoke all on function public.consume_turso_package_upload_rate_limit()
  from public, anon, authenticated;
grant execute on function public.consume_turso_package_upload_rate_limit()
  to authenticated;

alter function public.reserve_turso_package_upload(
  uuid, uuid, uuid, text, text, bigint, bigint
) owner to postgres;
revoke all on function public.reserve_turso_package_upload(
  uuid, uuid, uuid, text, text, bigint, bigint
) from public, anon, authenticated;
grant execute on function public.reserve_turso_package_upload(
  uuid, uuid, uuid, text, text, bigint, bigint
) to service_role;

comment on table private.turso_upload_limits is
  'Conservative launch guardrails for Turso packages; adjust after confirming provider plans and budgets.';
comment on table private.turso_global_package_usage is
  'Persistent reservation totals; only reduce after verified deletion of the corresponding Turso blob.';

notify pgrst, 'reload schema';