-- Close default API grants and expose only the operations used by the app.
-- Row policies remain the row-level authority; column grants narrow mutable
-- fields, while publication/attempt writes stay behind validated RPCs.
set lock_timeout = '5s';
set statement_timeout = '30s';

alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated;

revoke all privileges on table
  public.profiles,
  public.exams,
  public.questions,
  public.attempts,
  public.attempt_answers,
  public.favorites,
  public.topics,
  public.exam_topics,
  public.topic_follows,
  public.collections,
  public.collection_exams,
  public.profile_follows,
  public.question_comments,
  public.comment_votes,
  public.content_files,
  public.exam_versions,
  public.exam_media,
  public.media_assets,
  public.question_reports,
  public.user_roles
from anon, authenticated;

-- Public reads are explicitly listed. Question answer/rubric fields remain
-- unavailable through the Data API; answer keys live in private.question_keys.
grant select on table
  public.profiles,
  public.exams,
  public.topics,
  public.exam_topics,
  public.topic_follows,
  public.collections,
  public.collection_exams,
  public.profile_follows,
  public.question_comments,
  public.content_files,
  public.exam_versions,
  public.exam_media,
  public.media_assets
to anon, authenticated;
grant select (id, exam_id, position, topic, statement, options, created_at)
  on table public.questions to anon, authenticated;
grant select on table
  public.attempts,
  public.attempt_answers,
  public.favorites,
  public.question_reports,
  public.user_roles
to authenticated;
grant select on table public.comment_votes to authenticated;

-- Profile fields users are allowed to edit. Identity and timestamps stay fixed.
do $$
declare
  v_editable_columns text[] := array['display_name', 'avatar_url'];
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles'
      and column_name = 'username'
  ) then
    v_editable_columns := array_append(v_editable_columns, 'username');
  end if;
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles'
      and column_name = 'bio'
  ) then
    v_editable_columns := array_append(v_editable_columns, 'bio');
  end if;
  execute format(
    'grant update (%s) on table public.profiles to authenticated',
    array_to_string(v_editable_columns, ', ')
  );
end
$$;

-- User-owned library and follow actions.
grant insert (user_id, exam_id), update (user_id, exam_id), delete
  on table public.favorites to authenticated;
grant insert (user_id, topic_id), delete
  on table public.topic_follows to authenticated;
grant insert (owner_id, title, description, is_public),
  update (title, description, is_public), delete
  on table public.collections to authenticated;
grant insert (collection_id, exam_id, position),
  update (collection_id, exam_id, position), delete
  on table public.collection_exams to authenticated;
grant insert (follower_id, followed_id), delete
  on table public.profile_follows to authenticated;

-- Discussion actions. Vote identities are private; moderators can change only
-- moderation fields and cannot rewrite a report's original evidence.
grant insert (question_id, author_id, parent_id, body),
  update (body), delete
  on table public.question_comments to authenticated;
grant update (status, moderated_by, moderated_at)
  on table public.question_comments to authenticated;
grant insert (comment_id, user_id), delete
  on table public.comment_votes to authenticated;
grant insert (comment_id, reporter_id, reason, details),
  update (status, reviewed_by, reviewed_at)
  on table public.question_reports to authenticated;

-- Publishing, answer keys, attempts and package metadata use validated RPCs or
-- server-side package registration; clients cannot mutate their rows directly.
grant insert (owner_id, object_key, sha256, mime_type, byte_size, width, height),
  delete on table public.media_assets to authenticated;
grant insert (exam_id, asset_id, question_id, question_position, role, alt_text),
  update (exam_id, asset_id, question_id, question_position, role, alt_text),
  delete on table public.exam_media to authenticated;
grant insert (owner_id, exam_id, exam_version_id, provider, object_key,
  original_name, mime_type, content_encoding, sha256, uncompressed_bytes,
  compressed_bytes, status)
  on table public.content_files to authenticated;

-- Do not let a content owner remove a media asset while any proof still uses it.
drop policy if exists media_assets_delete on public.media_assets;
create policy media_assets_delete on public.media_assets
for delete to authenticated
using (
  owner_id = (select auth.uid())
  and not exists (
    select 1 from public.exam_media em where em.asset_id = media_assets.id
  )
);

-- A vote is private to its voter. Public vote totals should be exposed through
-- an aggregate view if/when the app adds that surface.
drop policy if exists comment_votes_public_read on public.comment_votes;
drop policy if exists comment_votes_owner_read on public.comment_votes;
create policy comment_votes_owner_read on public.comment_votes
for select to authenticated using (user_id = (select auth.uid()));

-- Content file records are immutable to client roles after insertion. Cleanup
-- of package bytes and metadata must be a trusted maintenance operation.
drop policy if exists content_files_owner_update on public.content_files;
drop policy if exists content_files_owner_delete on public.content_files;

-- Remove overlapping historical Storage delete policies. Only orphaned bytes
-- under the caller's prefix can be deleted directly; referenced content stays.
drop policy if exists exam_content_delete on storage.objects;
drop policy if exists exam_media_storage_delete on storage.objects;
create policy exam_content_delete on storage.objects
for delete to authenticated
using (
  bucket_id = 'exam-content'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and not exists (
    select 1 from public.media_assets ma where ma.object_key = name
  )
  and not exists (
    select 1 from public.content_files cf where cf.object_key = name
  )
);

comment on table public.content_files is
  'Package metadata is client-readable under RLS and insert-only; trusted cleanup owns deletion.';
comment on policy media_assets_delete on public.media_assets is
  'Owners may remove only assets that are not attached to any exam.';

notify pgrst, 'reload schema';
