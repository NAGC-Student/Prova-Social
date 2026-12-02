CREATE TABLE IF NOT EXISTS content_packages (
  package_key TEXT PRIMARY KEY NOT NULL,
  owner_id TEXT NOT NULL,
  exam_id TEXT NOT NULL,
  exam_version_id TEXT NOT NULL,
  original_name TEXT NOT NULL
    CHECK (original_name IN ('questions.json.gz', 'manifest.json.gz')),
  sha256 TEXT NOT NULL
    CHECK (length(sha256) = 64 AND sha256 NOT GLOB '*[^0-9a-f]*'),
  compressed_bytes INTEGER NOT NULL
    CHECK (compressed_bytes BETWEEN 1 AND 4194304),
  uncompressed_bytes INTEGER NOT NULL
    CHECK (uncompressed_bytes BETWEEN 1 AND 16777216),
  data BLOB NOT NULL,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
  CHECK (length(data) = compressed_bytes)
);

CREATE INDEX IF NOT EXISTS content_packages_owner_exam_idx
  ON content_packages (owner_id, exam_id, exam_version_id);
