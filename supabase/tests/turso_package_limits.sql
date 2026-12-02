-- Quota, rate-limit, and idempotent reservation checks for Turso packages.
-- Runs only in the disposable database created by scripts/local_db_test.sh.
\set ON_ERROR_STOP on

begin;

insert into auth.users (id, raw_user_meta_data)
values (
  '11111111-1111-4111-8111-111111111111',
  '{"display_name":"Turso quota test"}'
);

set role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '11111111-1111-4111-8111-111111111111',
  false
);
select set_config(
  'test.turso_exam_id',
  public.publish_exam(
    'Prova quota Turso',
    'Teste',
    'Fixture local',
    'community',
    2026,
    30,
    '[{"statement":"Questão de teste?","options":["A","B"],"correct_index":0}]'
  )::text,
  false
);
select set_config(
  'test.turso_version_id',
  (
    select current_version_id::text
    from public.exams
    where id = current_setting('test.turso_exam_id')::uuid
  ),
  false
);

do $$
declare
  v_allowed boolean;
  v_retry integer;
begin
  for i in 1..10 loop
    select allowed, retry_after_seconds
      into v_allowed, v_retry
    from public.consume_turso_package_upload_rate_limit();
    if not v_allowed or v_retry <> 0 then
      raise exception 'upload rate limit rejected request %', i;
    end if;
  end loop;

  select allowed, retry_after_seconds
    into v_allowed, v_retry
  from public.consume_turso_package_upload_rate_limit();
  if v_allowed or v_retry < 1 then
    raise exception 'upload rate limit did not reject request 11';
  end if;
end
$$;

do $$
declare
  v_rejected boolean := false;
begin
  begin
    perform public.reserve_turso_package_upload(
      '11111111-1111-4111-8111-111111111111',
      current_setting('test.turso_exam_id')::uuid,
      current_setting('test.turso_version_id')::uuid,
      'questions.json.gz',
      repeat('a', 64),
      100,
      1000
    );
  exception when insufficient_privilege then
    v_rejected := true;
  end;
  if not v_rejected then
    raise exception 'authenticated users can call the service-only reservation RPC';
  end if;
end
$$;

reset role;

update private.turso_upload_limits
set max_user_packages_per_month = 10,
    max_user_bytes_per_month = 150,
    max_project_packages = 10,
    max_project_bytes = 200
where singleton = true;

set role service_role;
do $$
declare
  v_result jsonb;
  v_file_id uuid;
begin
  v_result := public.reserve_turso_package_upload(
    '11111111-1111-4111-8111-111111111111',
    current_setting('test.turso_exam_id')::uuid,
    current_setting('test.turso_version_id')::uuid,
    'questions.json.gz',
    repeat('a', 64),
    100,
    1000
  );
  if v_result ->> 'result' <> 'reserved'
     or v_result #>> '{file,status}' <> 'pending' then
    raise exception 'first upload was not reserved as pending: %', v_result;
  end if;
  v_file_id := (v_result #>> '{file,id}')::uuid;

  v_result := public.reserve_turso_package_upload(
    '11111111-1111-4111-8111-111111111111',
    current_setting('test.turso_exam_id')::uuid,
    current_setting('test.turso_version_id')::uuid,
    'questions.json.gz',
    repeat('a', 64),
    100,
    1000
  );
  if v_result ->> 'result' <> 'existing'
     or (v_result #>> '{file,id}')::uuid <> v_file_id then
    raise exception 'same package retry was not idempotent: %', v_result;
  end if;

  v_result := public.reserve_turso_package_upload(
    '11111111-1111-4111-8111-111111111111',
    current_setting('test.turso_exam_id')::uuid,
    current_setting('test.turso_version_id')::uuid,
    'questions.json.gz',
    repeat('b', 64),
    101,
    1000
  );
  if v_result ->> 'result' <> 'conflict'
     or v_result ->> 'code' <> 'package_version_immutable' then
    raise exception 'a different hash replaced an immutable package: %', v_result;
  end if;

  v_result := public.reserve_turso_package_upload(
    '11111111-1111-4111-8111-111111111111',
    current_setting('test.turso_exam_id')::uuid,
    current_setting('test.turso_version_id')::uuid,
    'manifest.json.gz',
    repeat('a', 64),
    50,
    1000
  );
  if v_result ->> 'result' <> 'conflict'
     or v_result ->> 'code' <> 'package_hash_already_registered' then
    raise exception 'a package hash was reused across immutable slots: %', v_result;
  end if;

  v_result := public.reserve_turso_package_upload(
    '11111111-1111-4111-8111-111111111111',
    current_setting('test.turso_exam_id')::uuid,
    current_setting('test.turso_version_id')::uuid,
    'manifest.json.gz',
    repeat('c', 64),
    60,
    1000
  );
  if v_result ->> 'result' <> 'quota_exceeded'
     or v_result ->> 'scope' <> 'owner_monthly' then
    raise exception 'per-owner monthly byte quota was not enforced: %', v_result;
  end if;

end
$$;
reset role;

update private.turso_upload_limits
set max_user_bytes_per_month = 300
where singleton = true;

set role service_role;
do $$
declare
  v_result jsonb;
begin
  v_result := public.reserve_turso_package_upload(
    '11111111-1111-4111-8111-111111111111',
    current_setting('test.turso_exam_id')::uuid,
    current_setting('test.turso_version_id')::uuid,
    'manifest.json.gz',
    repeat('d', 64),
    101,
    1000
  );
  if v_result ->> 'result' <> 'capacity_reached'
     or v_result ->> 'scope' <> 'project' then
    raise exception 'project-wide storage cap was not enforced: %', v_result;
  end if;
end
$$;
reset role;

do $$
begin
  if (select package_count from private.turso_global_package_usage
      where singleton = true) <> 1
     or (select compressed_bytes from private.turso_global_package_usage
         where singleton = true) <> 100
     or (select count(*) from public.content_files
         where provider = 'turso') <> 1 then
    raise exception 'retries or rejected reservations consumed quota';
  end if;
end
$$;

set role anon;
select set_config('request.jwt.claim.sub', '', false);
do $$
begin
  if exists (
    select 1 from public.content_files
    where provider = 'turso' and status = 'pending'
  ) then
    raise exception 'anonymous users can read pending package metadata';
  end if;
end
$$;
reset role;

rollback;
