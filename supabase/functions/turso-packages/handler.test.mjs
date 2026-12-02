import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import test from 'node:test';
import { createHandler } from './handler.ts';

const ownerId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const examId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const examVersionId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const fileId = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const apiKey = 'test-publishable-key';
const serviceRoleKey = 'server-only-service-role';
const token = 'test-turso-token';
const databaseUrl = 'https://db-org.turso.io';

function packageBytes(name = 'questions.json.gz') {
  const payload =
    name === 'questions.json.gz'
      ? {
          schemaVersion: 1,
          examId,
          examVersionId,
          questions: [{ id: 'q-1', statement: 'A?', options: ['A', 'B'] }],
        }
      : {
          schemaVersion: 1,
          examId,
          examVersionId,
          questionsFileId: fileId,
          media: [],
        };
  const raw = Buffer.from(JSON.stringify(payload));
  const bytes = new Uint8Array(gzipSync(raw));
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  return { bytes, sha256, uncompressedBytes: raw.length, payload };
}

function makeHandler(fetcher) {
  return createHandler({
    env: {
      get(name) {
        return {
          SUPABASE_URL: 'https://project.supabase.co',
          SUPABASE_ANON_KEY: apiKey,
          SUPABASE_SERVICE_ROLE_KEY: serviceRoleKey,
          TURSO_DATABASE_URL: databaseUrl,
          TURSO_AUTH_TOKEN: token,
        }[name];
      },
    },
    fetcher,
  });
}

function request(body, { authorization = 'Bearer user-session', headers = {} } = {}) {
  return new Request('https://project.supabase.co/functions/v1/turso-packages', {
    method: 'POST',
    headers: {
      authorization,
      'content-type': 'application/json',
      ...headers,
    },
    body: JSON.stringify(body),
  });
}

function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

function okTursoResponse(result = {}) {
  return jsonResponse({
    results: [{ type: 'ok', response: { type: 'execute', result } }],
  });
}

function packageMetadata(file, overrides = {}) {
  const objectKey =
    `turso/${ownerId}/exams/${examId}/versions/${examVersionId}` +
    `/content/${file.sha256}.json.gz`;
  return {
    id: fileId,
    owner_id: ownerId,
    exam_id: examId,
    exam_version_id: examVersionId,
    provider: 'turso',
    object_key: objectKey,
    original_name: 'questions.json.gz',
    mime_type: 'application/json',
    content_encoding: 'gzip',
    sha256: file.sha256,
    compressed_bytes: file.bytes.length,
    uncompressed_bytes: file.uncompressedBytes,
    status: 'ready',
    ...overrides,
  };
}

test('reserves, uploads, and finalizes an immutable package exactly once', async () => {
  const file = packageBytes();
  const calls = [];
  const pendingMetadata = packageMetadata(file, { status: 'pending' });
  const handler = makeHandler(async (input, init = {}) => {
    const url = new URL(String(input));
    calls.push({ url, init });
    if (url.pathname === '/auth/v1/user') return jsonResponse({ id: ownerId });
    if (
      url.pathname ===
      '/rest/v1/rpc/consume_turso_package_upload_rate_limit'
    ) {
      return jsonResponse([{ allowed: true, retry_after_seconds: 0 }]);
    }
    if (url.pathname === '/rest/v1/rpc/reserve_turso_package_upload') {
      assert.equal(init.headers.apikey, serviceRoleKey);
      assert.equal(init.headers.authorization, `Bearer ${serviceRoleKey}`);
      const reservation = JSON.parse(init.body);
      assert.equal(reservation.p_owner_id, ownerId);
      assert.equal(reservation.p_exam_id, examId);
      assert.equal(reservation.p_exam_version_id, examVersionId);
      assert.equal(reservation.p_sha256, file.sha256);
      return jsonResponse({ result: 'reserved', file: pendingMetadata });
    }
    if (url.pathname === '/v2/pipeline') {
      assert.equal(init.headers.authorization, `Bearer ${token}`);
      const pipeline = JSON.parse(init.body);
      assert.match(pipeline.requests[0].stmt.sql, /INSERT INTO content_packages/);
      assert.equal(pipeline.requests[0].stmt.args[8].type, 'blob');
      assert.equal(
        pipeline.requests[0].stmt.args[8].base64,
        Buffer.from(file.bytes).toString('base64'),
      );
      assert.equal(
        pipeline.requests[0].stmt.args[0].value,
        `turso/${ownerId}/exams/${examId}/versions/${examVersionId}/content/${file.sha256}.json.gz`,
      );
      return okTursoResponse();
    }
    if (url.pathname === '/rest/v1/content_files' && init.method === 'PATCH') {
      assert.equal(init.headers.apikey, serviceRoleKey);
      assert.equal(init.headers.authorization, `Bearer ${serviceRoleKey}`);
      assert.equal(url.searchParams.get('id'), `eq.${fileId}`);
      assert.equal(url.searchParams.get('status'), 'eq.pending');
      assert.deepEqual(JSON.parse(init.body), { status: 'ready' });
      return jsonResponse([packageMetadata(file)]);
    }
    throw new Error(`Unexpected request: ${url.pathname}`);
  });

  const response = await handler(
    request({
      action: 'upload',
      examId,
      examVersionId,
      originalName: 'questions.json.gz',
      sha256: file.sha256,
      uncompressedBytes: file.uncompressedBytes,
      packageBase64: Buffer.from(file.bytes).toString('base64'),
    }),
  );
  assert.equal(response.status, 201);
  assert.equal((await response.json()).provider, 'turso');
  assert.equal(calls.filter(({ url }) => url.pathname === '/v2/pipeline').length, 1);
  assert.equal(
    calls.filter(({ url }) => url.pathname === '/rest/v1/content_files').length,
    1,
  );
});

test('rejects uploads for proofs the authenticated caller does not own', async () => {
  const file = packageBytes();
  let tursoCalled = false;
  const handler = makeHandler(async (input) => {
    const url = new URL(String(input));
    if (url.pathname === '/auth/v1/user') return jsonResponse({ id: ownerId });
    if (
      url.pathname ===
      '/rest/v1/rpc/consume_turso_package_upload_rate_limit'
    ) {
      return jsonResponse([{ allowed: true, retry_after_seconds: 0 }]);
    }
    if (url.pathname === '/rest/v1/rpc/reserve_turso_package_upload') {
      return jsonResponse({ result: 'forbidden', code: 'exam_not_owned' });
    }
    if (url.pathname === '/v2/pipeline') tursoCalled = true;
    throw new Error(`Unexpected request: ${url.pathname}`);
  });
  const response = await handler(
    request({
      action: 'upload',
      examId,
      examVersionId,
      originalName: 'questions.json.gz',
      sha256: file.sha256,
      uncompressedBytes: file.uncompressedBytes,
      packageBase64: Buffer.from(file.bytes).toString('base64'),
    }),
  );
  assert.equal(response.status, 403);
  assert.deepEqual(await response.json(), { error: 'exam_not_owned' });
  assert.equal(tursoCalled, false);
});

test('requires a valid Supabase user session for package uploads', async () => {
  let upstreamCalled = false;
  const handler = makeHandler(async () => {
    upstreamCalled = true;
    return jsonResponse({ error: 'invalid token' }, 401);
  });
  const response = await handler(
    request(
      { action: 'upload' },
      { authorization: `Bearer ${apiKey}` },
    ),
  );
  assert.equal(response.status, 401);
  assert.deepEqual(await response.json(), {
    error: 'authentication_required',
  });
  assert.equal(upstreamCalled, true);
});

test('rejects a package whose bytes do not match the declared hash', async () => {
  const file = packageBytes();
  let tursoCalled = false;
  const handler = makeHandler(async (input) => {
    const url = new URL(String(input));
    if (url.pathname === '/auth/v1/user') return jsonResponse({ id: ownerId });
    if (
      url.pathname ===
      '/rest/v1/rpc/consume_turso_package_upload_rate_limit'
    ) {
      return jsonResponse([{ allowed: true, retry_after_seconds: 0 }]);
    }
    if (url.pathname === '/v2/pipeline') tursoCalled = true;
    throw new Error(`Unexpected request: ${url.pathname}`);
  });
  const response = await handler(
    request({
      action: 'upload',
      examId,
      examVersionId,
      originalName: 'questions.json.gz',
      sha256: 'f'.repeat(64),
      uncompressedBytes: file.uncompressedBytes,
      packageBase64: Buffer.from(file.bytes).toString('base64'),
    }),
  );
  assert.equal(response.status, 400);
  assert.deepEqual(await response.json(), { error: 'sha256_mismatch' });
  assert.equal(tursoCalled, false);
});

test('rejects upload requests over the per-user rate limit before parsing bytes', async () => {
  const file = packageBytes();
  let reservationCalled = false;
  const handler = makeHandler(async (input) => {
    const url = new URL(String(input));
    if (url.pathname === '/auth/v1/user') return jsonResponse({ id: ownerId });
    if (
      url.pathname ===
      '/rest/v1/rpc/consume_turso_package_upload_rate_limit'
    ) {
      return jsonResponse([{ allowed: false, retry_after_seconds: 37 }]);
    }
    if (url.pathname === '/rest/v1/rpc/reserve_turso_package_upload') {
      reservationCalled = true;
    }
    throw new Error(`Unexpected request: ${url.pathname}`);
  });
  const response = await handler(
    request({
      action: 'upload',
      examId,
      examVersionId,
      originalName: 'questions.json.gz',
      sha256: file.sha256,
      uncompressedBytes: file.uncompressedBytes,
      packageBase64: Buffer.from(file.bytes).toString('base64'),
    }),
  );
  assert.equal(response.status, 429);
  assert.equal(response.headers.get('retry-after'), '37');
  assert.deepEqual(await response.json(), { error: 'upload_rate_limited' });
  assert.equal(reservationCalled, false);
});

test('returns monthly quota errors without writing package bytes', async () => {
  const file = packageBytes();
  let tursoCalled = false;
  const handler = makeHandler(async (input) => {
    const url = new URL(String(input));
    if (url.pathname === '/auth/v1/user') return jsonResponse({ id: ownerId });
    if (
      url.pathname ===
      '/rest/v1/rpc/consume_turso_package_upload_rate_limit'
    ) {
      return jsonResponse([{ allowed: true, retry_after_seconds: 0 }]);
    }
    if (url.pathname === '/rest/v1/rpc/reserve_turso_package_upload') {
      return jsonResponse({
        result: 'quota_exceeded',
        scope: 'owner_monthly',
        retry_after_seconds: 86400,
      });
    }
    if (url.pathname === '/v2/pipeline') tursoCalled = true;
    throw new Error(`Unexpected request: ${url.pathname}`);
  });
  const response = await handler(
    request({
      action: 'upload',
      examId,
      examVersionId,
      originalName: 'questions.json.gz',
      sha256: file.sha256,
      uncompressedBytes: file.uncompressedBytes,
      packageBase64: Buffer.from(file.bytes).toString('base64'),
    }),
  );
  assert.equal(response.status, 429);
  assert.equal(response.headers.get('retry-after'), '86400');
  assert.deepEqual(await response.json(), {
    error: 'package_monthly_quota_exceeded',
  });
  assert.equal(tursoCalled, false);
});

test('returns an existing ready package without rewriting Turso', async () => {
  const file = packageBytes();
  const metadata = packageMetadata(file);
  let tursoCalled = false;
  const handler = makeHandler(async (input) => {
    const url = new URL(String(input));
    if (url.pathname === '/auth/v1/user') return jsonResponse({ id: ownerId });
    if (
      url.pathname ===
      '/rest/v1/rpc/consume_turso_package_upload_rate_limit'
    ) {
      return jsonResponse([{ allowed: true, retry_after_seconds: 0 }]);
    }
    if (url.pathname === '/rest/v1/rpc/reserve_turso_package_upload') {
      return jsonResponse({ result: 'existing', file: metadata });
    }
    if (url.pathname === '/v2/pipeline') tursoCalled = true;
    throw new Error(`Unexpected request: ${url.pathname}`);
  });
  const response = await handler(
    request({
      action: 'upload',
      examId,
      examVersionId,
      originalName: 'questions.json.gz',
      sha256: file.sha256,
      uncompressedBytes: file.uncompressedBytes,
      packageBase64: Buffer.from(file.bytes).toString('base64'),
    }),
  );
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), metadata);
  assert.equal(tursoCalled, false);
});

test('rejects public downloads when RLS does not expose package metadata', async () => {
  let tursoCalled = false;
  const handler = makeHandler(async (input) => {
    const url = new URL(String(input));
    if (url.pathname === '/rest/v1/content_files') return jsonResponse([]);
    if (url.pathname === '/v2/pipeline') tursoCalled = true;
    throw new Error(`Unexpected request: ${url.pathname}`);
  });
  const response = await handler(request({ action: 'download', fileId }));
  assert.equal(response.status, 404);
  assert.equal(tursoCalled, false);
});

test('downloads only the RLS-visible, hash-matching package blob', async () => {
  const file = packageBytes();
  const metadata = packageMetadata(file);
  const storedRow = [
    { type: 'text', value: metadata.object_key },
    { type: 'text', value: ownerId },
    { type: 'text', value: examId },
    { type: 'text', value: examVersionId },
    { type: 'text', value: 'questions.json.gz' },
    { type: 'text', value: file.sha256 },
    { type: 'integer', value: String(file.bytes.length) },
    { type: 'integer', value: String(file.uncompressedBytes) },
    { type: 'blob', base64: Buffer.from(file.bytes).toString('base64') },
  ];
  const handler = makeHandler(async (input, init = {}) => {
    const url = new URL(String(input));
    if (url.pathname === '/rest/v1/content_files') {
      return jsonResponse([metadata]);
    }
    if (url.pathname === '/v2/pipeline') {
      assert.equal(init.headers.authorization, `Bearer ${token}`);
      return okTursoResponse({ rows: [storedRow] });
    }
    throw new Error(`Unexpected request: ${url.pathname}`);
  });
  const response = await handler(request({ action: 'download', fileId }));
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('content-type'), 'application/octet-stream');
  assert.deepEqual(new Uint8Array(await response.arrayBuffer()), file.bytes);
});

test('rejects caller-supplied oversized request bodies before parsing', async () => {
  const handler = makeHandler(async () => {
    throw new Error('No upstream request expected');
  });
  const oversized = new Request(
    'https://project.supabase.co/functions/v1/turso-packages',
    {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'content-length': String(6 * 1024 * 1024 + 1),
      },
      body: '{}',
    },
  );
  const response = await handler(oversized);
  assert.equal(response.status, 413);
  assert.deepEqual(await response.json(), { error: 'request_too_large' });
});
