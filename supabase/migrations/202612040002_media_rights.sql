-- Media rights (ADR-0006/0007, AGENTS.md §11): record authorship, license and
-- origin URL per image so the app can enforce compatible licenses before any
-- redistribution. Legacy rows keep NULL (they predate the requirement); new
-- uploads are expected to provide the fields.
--
-- Idempotent: columns and grants are added defensively.

alter table public.media_assets
  add column if not exists author_name text
    check (author_name is null or char_length(author_name) between 1 and 200),
  add column if not exists license text
    check (license is null or char_length(license) between 1 and 100),
  add column if not exists source_url text
    check (
      source_url is null
      or (
        char_length(source_url) between 10 and 500
        and source_url ~ '^https://[^[:space:]/?#]+([/?#][^[:space:]]*)?$'
        and split_part(split_part(source_url, '://', 2), '/', 1) not like '%@%'
      )
    );

-- Column-level grants accumulate, so re-granting only the new columns keeps the
-- existing insert grant intact.
grant insert (author_name, license, source_url)
  on table public.media_assets to authenticated;

notify pgrst, 'reload schema';