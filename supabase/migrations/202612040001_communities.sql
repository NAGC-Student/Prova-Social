-- Communities (ADR-0010): suggested/active/dormant/archived/reopened lifecycle,
-- membership and entity-based candidates. Depends on the social graph
-- (202611070001_social_graph.sql) and the moderation role
-- (202611070003_moderation.sql).
--
-- Idempotent: tables, policies and grants are recreated defensively. The
-- moderation role is granted out of band; no policy lets a user self-grant it.

create table if not exists public.communities (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  name text not null check (char_length(name) between 2 and 120),
  description text not null default '' check (char_length(description) <= 1000),
  status text not null default 'suggested'
    check (status in ('suggested', 'active', 'dormant', 'archived', 'reopened')),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  last_activity_at timestamptz not null default now(),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.community_members (
  community_id uuid not null references public.communities(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member'
    check (role in ('member', 'owner', 'moderator')),
  created_at timestamptz not null default now(),
  primary key (community_id, user_id)
);

create table if not exists public.community_candidates (
  id uuid primary key default gen_random_uuid(),
  entity_type text not null
    check (entity_type in ('exam', 'question', 'banca', 'topic', 'intent')),
  entity_key text not null check (char_length(entity_key) between 1 and 200),
  entity_id text,
  entity_name text,
  status text not null default 'pending'
    check (status in ('pending', 'suggested', 'active', 'dismissed')),
  intent_signals jsonb not null default '[]'::jsonb
    check (jsonb_typeof(intent_signals) = 'array'),
  suggested_community_id uuid references public.communities(id) on delete set null,
  community_id uuid references public.communities(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (entity_type, entity_key)
);

create index if not exists communities_status_created_idx
  on public.communities(status, created_at desc);
create index if not exists community_members_user_id_idx
  on public.community_members(user_id);
create index if not exists community_candidates_community_id_idx
  on public.community_candidates(community_id);
create index if not exists community_candidates_status_created_idx
  on public.community_candidates(status, created_at desc);

create or replace function private.set_community_archive_time()
returns trigger language plpgsql set search_path = pg_catalog
as $$
begin
  if new.status = 'archived' and old.status <> 'archived' then
    new.archived_at := coalesce(new.archived_at, now());
  end if;
  return new;
end;
$$;
drop trigger if exists set_community_archive_time on public.communities;
create trigger set_community_archive_time
  before update of status on public.communities
  for each row execute function private.set_community_archive_time();

alter table public.communities
  add column if not exists last_activity_at timestamptz not null default now(),
  add column if not exists archived_at timestamptz;
alter table public.community_candidates
  alter column community_id drop not null,
  add column if not exists entity_id text,
  add column if not exists entity_name text,
  add column if not exists status text not null default 'pending',
  add column if not exists intent_signals jsonb not null default '[]'::jsonb,
  add column if not exists suggested_community_id uuid references public.communities(id) on delete set null;

alter table public.communities enable row level security;
alter table public.community_members enable row level security;
alter table public.community_candidates enable row level security;

-- Communities are public and searchable in every state; archived is read-only by
-- convention (the app hides mutations), while owner/moderator may still update.
drop policy if exists communities_public_read on public.communities;
create policy communities_public_read on public.communities
  for select to anon, authenticated using (true);

drop policy if exists communities_owner_insert on public.communities;
create policy communities_owner_insert on public.communities
  for insert to authenticated with check (owner_id = (select auth.uid()));

drop policy if exists communities_owner_update on public.communities;
create policy communities_owner_update on public.communities
  for update to authenticated
  using (owner_id = (select auth.uid()) or (select private.is_moderator()))
  with check (owner_id = (select auth.uid()) or (select private.is_moderator()));

drop policy if exists communities_owner_delete on public.communities;
create policy communities_owner_delete on public.communities
  for delete to authenticated
  using (owner_id = (select auth.uid()) or (select private.is_moderator()));

drop policy if exists community_members_public_read on public.community_members;
create policy community_members_public_read on public.community_members
  for select to anon, authenticated using (true);

drop policy if exists community_members_owner_insert on public.community_members;
create policy community_members_owner_insert on public.community_members
  for insert to authenticated with check (
    user_id = (select auth.uid())
    and (
      role = 'member'
      or (role = 'owner' and exists (
        select 1 from public.communities c
        where c.id = community_id and c.owner_id = (select auth.uid())
      ))
    )
    and exists (
      select 1 from public.communities c
      where c.id = community_id and c.status <> 'archived'
    )
  );

drop policy if exists community_members_owner_delete on public.community_members;
create policy community_members_owner_delete on public.community_members
  for delete to authenticated
  using (user_id = (select auth.uid()) or (select private.is_moderator()));

drop policy if exists community_candidates_read on public.community_candidates;
create policy community_candidates_read on public.community_candidates
  for select to authenticated using ((select private.is_moderator()));

drop policy if exists community_candidates_owner_insert on public.community_candidates;
create policy community_candidates_owner_insert on public.community_candidates
  for insert to authenticated with check (
    exists (
      select 1 from public.community_members cm
      where cm.community_id = community_candidates.community_id
        and cm.user_id = (select auth.uid())
        and cm.role in ('owner', 'moderator')
    )
  );

drop policy if exists community_candidates_owner_delete on public.community_candidates;
create policy community_candidates_owner_delete on public.community_candidates
  for delete to authenticated using (
    exists (
      select 1 from public.community_members cm
      where cm.community_id = community_candidates.community_id
        and cm.user_id = (select auth.uid())
        and cm.role in ('owner', 'moderator')
    )
    or (select private.is_moderator())
  );

revoke all privileges on table
  public.communities,
  public.community_members,
  public.community_candidates
from anon, authenticated;

grant select on table
  public.communities,
  public.community_members,
  public.community_candidates
to anon, authenticated;

grant insert (owner_id, slug, name, description, status),
  update (name, description, status, updated_at),
  delete on table public.communities to authenticated;

grant insert (community_id, user_id, role),
  delete on table public.community_members to authenticated;

grant insert (entity_type, entity_key, community_id),
  delete on table public.community_candidates to authenticated;

-- Candidate signals are written through a constrained RPC so users cannot
-- forge another student's intent or expose private study activity.
create or replace function public.find_or_create_community_candidate(
  p_entity_type text, p_entity_id text, p_entity_name text,
  p_user_id uuid, p_signal_type text
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare v_id uuid; v_key text; v_signal jsonb;
begin
  if auth.uid() is null or p_user_id <> auth.uid() then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  if p_entity_type not in ('exam','question','banca','topic','intent')
     or char_length(btrim(p_entity_id)) not between 1 and 200
     or char_length(btrim(p_entity_name)) not between 1 and 200
     or p_signal_type not in ('search','open','follow','attempt','discussion') then
    raise exception 'invalid community intent' using errcode = '22023';
  end if;
  v_key := lower(p_entity_type || ':' || btrim(p_entity_id));
  v_signal := jsonb_build_object('user_id', auth.uid(), 'signal_type', p_signal_type, 'created_at', now());
  insert into public.community_candidates(entity_type, entity_key, entity_id, entity_name, intent_signals)
  values (p_entity_type, v_key, btrim(p_entity_id), btrim(p_entity_name), jsonb_build_array(v_signal))
  on conflict (entity_type, entity_key) do update
    set entity_name = excluded.entity_name,
        intent_signals = case
          when exists (select 1 from jsonb_array_elements(public.community_candidates.intent_signals) s
                       where s->>'user_id' = auth.uid()::text)
          then public.community_candidates.intent_signals
          else public.community_candidates.intent_signals || excluded.intent_signals
        end
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.promote_community_candidate(
  p_candidate_id uuid, p_owner_id uuid, p_slug text, p_name text, p_description text
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
declare v_community_id uuid; v_candidate public.community_candidates%rowtype;
begin
  if auth.uid() is null or not private.is_moderator() then
    raise exception 'moderator required' using errcode = '42501';
  end if;
  if p_owner_id <> auth.uid() then
    raise exception 'invalid community owner' using errcode = '42501';
  end if;
  select * into v_candidate from public.community_candidates
   where id = p_candidate_id and status = 'pending' for update;
  if not found then raise exception 'candidate unavailable' using errcode = '22023'; end if;
  insert into public.communities(owner_id, slug, name, description, status)
  values (auth.uid(), p_slug, p_name, p_description, 'suggested') returning id into v_community_id;
  insert into public.community_members(community_id,user_id,role)
  values (v_community_id,auth.uid(),'owner');
  update public.community_candidates set status='suggested', community_id=v_community_id,
    suggested_community_id=v_community_id where id=p_candidate_id;
  return v_community_id;
end;
$$;

create or replace function public.dismiss_community_candidate(p_candidate_id uuid)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $$
begin
  if auth.uid() is null or not private.is_moderator() then
    raise exception 'moderator required' using errcode = '42501';
  end if;
  update public.community_candidates set status='dismissed' where id=p_candidate_id;
end;
$$;

create or replace function public.merge_communities(p_source_id uuid, p_target_id uuid, p_actor_id uuid)
returns void language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if auth.uid() is null or p_actor_id <> auth.uid() or not private.is_moderator() then
    raise exception 'moderator required' using errcode = '42501';
  end if;
  if p_source_id = p_target_id then raise exception 'invalid communities' using errcode = '22023'; end if;
  if not exists(select 1 from public.communities where id=p_source_id)
     or not exists(select 1 from public.communities where id=p_target_id) then
    raise exception 'community unavailable' using errcode = '22023';
  end if;
  insert into public.community_members(community_id,user_id,role)
  select p_target_id,user_id,'member' from public.community_members where community_id=p_source_id
  on conflict (community_id,user_id) do nothing;
  delete from public.community_members where community_id=p_source_id;
  update public.community_candidates set community_id=p_target_id, suggested_community_id=p_target_id
    where community_id=p_source_id;
  update public.communities set status='archived', archived_at=now(), updated_at=now()
    where id=p_source_id;
  update public.communities set last_activity_at=now(), updated_at=now()
    where id=p_target_id;
end;
$$;

create or replace function public.touch_community_activity(p_community_id uuid)
returns void language plpgsql security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.community_members
    where community_id=p_community_id and user_id=auth.uid()
  ) then raise exception 'community membership required' using errcode='42501'; end if;
  update public.communities set last_activity_at=now(), updated_at=now()
    where id=p_community_id and status <> 'archived';
end;
$$;

revoke all on function public.find_or_create_community_candidate(text,text,text,uuid,text) from public, anon;
revoke all on function public.promote_community_candidate(uuid,uuid,text,text,text) from public, anon;
revoke all on function public.dismiss_community_candidate(uuid) from public, anon;
revoke all on function public.merge_communities(uuid,uuid,uuid) from public, anon;
revoke all on function public.touch_community_activity(uuid) from public, anon;
grant execute on function public.find_or_create_community_candidate(text,text,text,uuid,text) to authenticated;
grant execute on function public.promote_community_candidate(uuid,uuid,text,text,text) to authenticated;
grant execute on function public.dismiss_community_candidate(uuid) to authenticated;
grant execute on function public.merge_communities(uuid,uuid,uuid) to authenticated;
grant execute on function public.touch_community_activity(uuid) to authenticated;

notify pgrst, 'reload schema';
