type Environment = {
  get(name: string): string | undefined;
};

type HandlerOptions = {
  env: Environment;
  fetcher?: typeof fetch;
};

type JsonRecord = Record<string, unknown>;

const maxRequestBytes = 6 * 1024 * 1024;
const maxCompressedBytes = 4 * 1024 * 1024;
const maxUncompressedBytes = 16 * 1024 * 1024;
const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const sha256Pattern = /^[0-9a-f]{64}$/;
const packageNames = new Set(['questions.json.gz', 'manifest.json.gz']);
const metadataColumns =
  'id,owner_id,exam_id,exam_version_id,provider,object_key,original_name,mime_type,content_encoding,sha256,compressed_bytes,uncompressed_bytes,status';
const allowedOrigins = new Set(['https://prova-social.pages.dev']);

class HttpError extends Error {
  readonly status: number;
  readonly code: string;
  readonly headers: Record<string, string>;

  constructor(
    status: number,
    code: string,
    headers: Record<string, string> = {},
  ) {
    super(code);
    this.status = status;
    this.code = code;
    this.headers = headers;
  }
}

function isRecord(value: unknown): value is JsonRecord {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function jsonResponse(
  body: JsonRecord,
  status: number,
  headers: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      ...headers,
    },
  });
}

function originAllowed(origin: string): boolean {
  if (allowedOrigins.has(origin)) return true;
  try {
    const url = new URL(origin);
    return (
      url.protocol === 'http:' &&
      (url.hostname === 'localhost' || url.hostname === '127.0.0.1')
    );
  } catch {
    return false;
  }
}

function corsHeaders(origin: string | null): Record<string, string> {
  return {
    ...(origin ? { 'access-control-allow-origin': origin } : {}),
    'access-control-allow-methods': 'POST, OPTIONS',
    'access-control-allow-headers': 'authorization, apikey, content-type, x-client-info',
    'access-control-expose-headers': 'retry-after',
    'access-control-max-age': '86400',
    vary: 'Origin',
  };
}

function parseUuid(value: unknown, field: string): string {
  if (typeof value !== 'string' || !uuidPattern.test(value)) {
    throw new HttpError(400, `invalid_${field}`);
  }
  return value.toLowerCase();
}

function requiredEnv(env: Environment, name: string): string {
  const value = env.get(name)?.trim();
  if (!value) throw new HttpError(503, 'service_not_configured');
  return value;
}

function parseUrl(value: string, allowLocalHttp = false): URL {
  try {
    const url = new URL(value);
    const validProtocol =
      url.protocol === 'https:' ||
      (allowLocalHttp &&
        url.protocol === 'http:' &&
        ['localhost', '127.0.0.1', 'kong', 'host.docker.internal'].includes(
          url.hostname,
        ));
    if (
      !validProtocol ||
      url.username ||
      url.password ||
      url.search ||
      url.hash
    ) {
      throw new Error();
    }
    return url;
  } catch {
    throw new HttpError(503, 'service_not_configured');
  }
}

async function readLimitedBody(request: Request): Promise<Uint8Array> {
  const contentLength = Number(request.headers.get('content-length'));
  if (Number.isFinite(contentLength) && contentLength > maxRequestBytes) {
    throw new HttpError(413, 'request_too_large');
  }
  if (!request.body) throw new HttpError(400, 'missing_request_body');

  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.length;
      if (total > maxRequestBytes) throw new HttpError(413, 'request_too_large');
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const result = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    result.set(chunk, offset);
    offset += chunk.length;
  }
  return result;
}

function decodeBase64(value: unknown): Uint8Array {
  if (
    typeof value !== 'string' ||
    !/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(
      value,
    )
  ) {
    throw new HttpError(400, 'invalid_package_bytes');
  }
  if (value.length > Math.ceil(maxCompressedBytes / 3) * 4) {
    throw new HttpError(413, 'package_too_large');
  }
  let binary: string;
  try {
    binary = atob(value);
  } catch {
    throw new HttpError(400, 'invalid_package_bytes');
  }
  if (binary.length < 1 || binary.length > maxCompressedBytes) {
    throw new HttpError(413, 'package_too_large');
  }
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

function encodeBase64(bytes: Uint8Array): string {
  let binary = '';
  for (let offset = 0; offset < bytes.length; offset += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(offset, offset + 0x8000));
  }
  return btoa(binary);
}

async function unpackAndValidatePackage(
  bytes: Uint8Array,
  expectedSize: number,
  fileName: string,
  examId: string,
  examVersionId: string,
): Promise<void> {
  if (
    bytes.length < 18 ||
    bytes[0] !== 0x1f ||
    bytes[1] !== 0x8b ||
    bytes[2] !== 8
  ) {
    throw new HttpError(400, 'invalid_gzip_package');
  }
  const trailerOffset = bytes.length - 4;
  const declaredSize = new DataView(
    bytes.buffer,
    bytes.byteOffset + trailerOffset,
    4,
  ).getUint32(0, true);
  if (declaredSize > maxUncompressedBytes || declaredSize !== expectedSize) {
    throw new HttpError(400, 'invalid_uncompressed_size');
  }

  let raw: Uint8Array;
  try {
    const stream = new Blob([bytes]).stream().pipeThrough(
      new DecompressionStream('gzip'),
    );
    const reader = stream.getReader();
    const chunks: Uint8Array[] = [];
    let total = 0;
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        total += value.length;
        if (total > maxUncompressedBytes) {
          await reader.cancel();
          throw new HttpError(413, 'package_expansion_too_large');
        }
        chunks.push(value);
      }
    } finally {
      reader.releaseLock();
    }
    raw = new Uint8Array(total);
    let offset = 0;
    for (const chunk of chunks) {
      raw.set(chunk, offset);
      offset += chunk.length;
    }
  } catch (error) {
    if (error instanceof HttpError) throw error;
    throw new HttpError(400, 'invalid_gzip_package');
  }
  if (raw.length !== expectedSize) {
    throw new HttpError(400, 'invalid_uncompressed_size');
  }

  let payload: unknown;
  try {
    payload = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(raw));
  } catch {
    throw new HttpError(400, 'invalid_package_json');
  }
  if (
    !isRecord(payload) ||
    payload.examId !== examId ||
    payload.examVersionId !== examVersionId ||
    payload.schemaVersion !== 1
  ) {
    throw new HttpError(400, 'invalid_package_identity');
  }
  if (fileName === 'questions.json.gz') {
    if (
      !Array.isArray(payload.questions) ||
      payload.questions.length < 1 ||
      payload.questions.length > 300
    ) {
      throw new HttpError(400, 'invalid_questions_package');
    }
  } else if (
    typeof payload.questionsFileId !== 'string' ||
    !Array.isArray(payload.media) ||
    payload.media.length > 900
  ) {
    throw new HttpError(400, 'invalid_manifest_package');
  }
}

async function requestJson(
  fetcher: typeof fetch,
  url: URL,
  init: RequestInit,
  failureStatus = 502,
  failureCode = 'upstream_rejected_request',
): Promise<unknown> {
  let response: Response;
  try {
    response = await fetcher(url, {
      ...init,
      redirect: 'error',
      signal: AbortSignal.timeout(15_000),
    });
  } catch {
    throw new HttpError(502, 'upstream_unavailable');
  }
  if (!response.ok) throw new HttpError(failureStatus, failureCode);
  try {
    return await response.json();
  } catch {
    throw new HttpError(502, 'upstream_invalid_response');
  }
}

function supabaseHeaders(
  apiKey: string,
  authorization: string,
): Record<string, string> {
  return { apikey: apiKey, authorization };
}

function restUrl(supabaseUrl: URL, table: string, query: URLSearchParams): URL {
  const url = new URL(`/rest/v1/${table}`, supabaseUrl);
  url.search = query.toString();
  return url;
}

async function getAuthenticatedUser(
  fetcher: typeof fetch,
  supabaseUrl: URL,
  apiKey: string,
  authorization: string | null,
): Promise<string> {
  if (!authorization || !/^Bearer \S+$/i.test(authorization)) {
    throw new HttpError(401, 'authentication_required');
  }
  const user = await requestJson(
    fetcher,
    new URL('/auth/v1/user', supabaseUrl),
    {
      headers: supabaseHeaders(apiKey, authorization),
    },
    401,
    'authentication_required',
  );
  if (!isRecord(user) || typeof user.id !== 'string' || !uuidPattern.test(user.id)) {
    throw new HttpError(401, 'authentication_required');
  }
  return user.id.toLowerCase();
}

function textArgument(value: string): JsonRecord {
  return { type: 'text', value };
}

function integerArgument(value: number): JsonRecord {
  return { type: 'integer', value: String(value) };
}

function blobArgument(value: Uint8Array): JsonRecord {
  return { type: 'blob', base64: encodeBase64(value) };
}

async function tursoExecute(
  fetcher: typeof fetch,
  databaseUrl: URL,
  token: string,
  sql: string,
  args: JsonRecord[] = [],
): Promise<JsonRecord> {
  const response = await requestJson(
    fetcher,
    new URL('/v2/pipeline', databaseUrl),
    {
      method: 'POST',
      headers: {
        authorization: `Bearer ${token}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        requests: [
          { type: 'execute', stmt: { sql, args } },
          { type: 'close' },
        ],
      }),
    },
  );
  if (!isRecord(response) || !Array.isArray(response.results)) {
    throw new HttpError(502, 'turso_invalid_response');
  }
  const result = response.results[0];
  if (
    !isRecord(result) ||
    result.type !== 'ok' ||
    !isRecord(result.response) ||
    result.response.type !== 'execute' ||
    !isRecord(result.response.result)
  ) {
    throw new HttpError(503, 'turso_query_failed');
  }
  return result.response.result;
}

function cellValue(cell: unknown): unknown {
  if (!isRecord(cell)) return undefined;
  if (cell.type === 'blob') return cell.base64;
  return cell.value;
}

function decodeTursoRow(row: unknown): JsonRecord | null {
  if (!Array.isArray(row) || row.length !== 9) return null;
  const [
    packageKey,
    ownerId,
    examId,
    examVersionId,
    originalName,
    hash,
    compressedBytes,
    uncompressedBytes,
    blob,
  ] = row.map(cellValue);
  if (
    typeof packageKey !== 'string' ||
    typeof ownerId !== 'string' ||
    typeof examId !== 'string' ||
    typeof examVersionId !== 'string' ||
    typeof originalName !== 'string' ||
    typeof hash !== 'string' ||
    typeof compressedBytes !== 'string' ||
    typeof uncompressedBytes !== 'string' ||
    typeof blob !== 'string'
  ) {
    return null;
  }
  return {
    packageKey,
    ownerId,
    examId,
    examVersionId,
    originalName,
    sha256: hash,
    compressedBytes: Number(compressedBytes),
    uncompressedBytes: Number(uncompressedBytes),
    blob,
  };
}

function packageKey(
  ownerId: string,
  examId: string,
  examVersionId: string,
  hash: string,
): string {
  return `turso/${ownerId}/exams/${examId}/versions/${examVersionId}/content/${hash}.json.gz`;
}

function parseMetadataSize(value: unknown): number | null {
  const size =
    typeof value === 'number'
      ? value
      : typeof value === 'string'
        ? Number(value)
        : NaN;
  return Number.isSafeInteger(size) ? size : null;
}

function matchingPackage(
  row: unknown,
  expected: {
    ownerId: string;
    examId: string;
    examVersionId: string;
    fileName: string;
    sha256: string;
    compressedBytes: number;
    uncompressedBytes: number;
    objectKey: string;
  },
  status: 'pending' | 'ready' = 'ready',
): row is JsonRecord {
  return (
    isRecord(row) &&
    row.provider === 'turso' &&
    row.status === status &&
    row.mime_type === 'application/json' &&
    row.content_encoding === 'gzip' &&
    row.owner_id === expected.ownerId &&
    row.exam_id === expected.examId &&
    row.exam_version_id === expected.examVersionId &&
    row.original_name === expected.fileName &&
    row.sha256 === expected.sha256 &&
    parseMetadataSize(row.compressed_bytes) === expected.compressedBytes &&
    parseMetadataSize(row.uncompressed_bytes) === expected.uncompressedBytes &&
    row.object_key === expected.objectKey
  );
}

async function enforceUploadRateLimit(
  fetcher: typeof fetch,
  supabaseUrl: URL,
  apiKey: string,
  authorization: string,
): Promise<void> {
  const result = await requestJson(
    fetcher,
    restUrl(
      supabaseUrl,
      'rpc/consume_turso_package_upload_rate_limit',
      new URLSearchParams(),
    ),
    {
      method: 'POST',
      headers: {
        ...supabaseHeaders(apiKey, authorization),
        'content-type': 'application/json',
      },
      body: '{}',
    },
    503,
    'upload_rate_limit_unavailable',
  );
  if (!Array.isArray(result) || !isRecord(result[0])) {
    throw new HttpError(502, 'supabase_invalid_response');
  }
  if (result[0].allowed === true) return;
  if (result[0].allowed !== false) {
    throw new HttpError(502, 'supabase_invalid_response');
  }
  const retryAfter = parseMetadataSize(result[0].retry_after_seconds);
  if (retryAfter === null || retryAfter < 1) {
    throw new HttpError(502, 'supabase_invalid_response');
  }
  throw new HttpError(429, 'upload_rate_limited', {
    'retry-after': String(retryAfter),
  });
}

async function uploadPackage(
  request: Request,
  body: JsonRecord,
  options: {
    env: Environment;
    fetcher: typeof fetch;
    supabaseUrl: URL;
    apiKey: string;
    databaseUrl: URL;
    tursoToken: string;
  },
): Promise<Response> {
  const authorization = request.headers.get('authorization');
  const ownerId = await getAuthenticatedUser(
    options.fetcher,
    options.supabaseUrl,
    options.apiKey,
    authorization,
  );
  await enforceUploadRateLimit(
    options.fetcher,
    options.supabaseUrl,
    options.apiKey,
    authorization!,
  );
  const examId = parseUuid(body.examId, 'exam_id');
  const examVersionId = parseUuid(body.examVersionId, 'exam_version_id');
  if (
    typeof body.originalName !== 'string' ||
    !packageNames.has(body.originalName)
  ) {
    throw new HttpError(400, 'invalid_package_name');
  }
  const fileName = body.originalName;
  const hash = body.sha256;
  if (typeof hash !== 'string' || !sha256Pattern.test(hash)) {
    throw new HttpError(400, 'invalid_sha256');
  }
  const uncompressedBytes = body.uncompressedBytes;
  if (
    typeof uncompressedBytes !== 'number' ||
    !Number.isSafeInteger(uncompressedBytes) ||
    uncompressedBytes < 1 ||
    uncompressedBytes > maxUncompressedBytes
  ) {
    throw new HttpError(413, 'invalid_uncompressed_size');
  }
  const bytes = decodeBase64(body.packageBase64);
  const actualHash = Array.from(
    new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)),
    (byte) => byte.toString(16).padStart(2, '0'),
  ).join('');
  if (actualHash !== hash) throw new HttpError(400, 'sha256_mismatch');
  await unpackAndValidatePackage(
    bytes,
    uncompressedBytes,
    fileName,
    examId,
    examVersionId,
  );

  const key = packageKey(ownerId, examId, examVersionId, hash);
  const expected = {
    ownerId,
    examId,
    examVersionId,
    fileName,
    sha256: hash,
    compressedBytes: bytes.length,
    uncompressedBytes,
    objectKey: key,
  };
  const serviceRoleKey = requiredEnv(
    options.env,
    'SUPABASE_SERVICE_ROLE_KEY',
  );
  const reservation = await requestJson(
    options.fetcher,
    restUrl(
      options.supabaseUrl,
      'rpc/reserve_turso_package_upload',
      new URLSearchParams(),
    ),
    {
      method: 'POST',
      headers: {
        apikey: serviceRoleKey,
        authorization: `Bearer ${serviceRoleKey}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        p_owner_id: ownerId,
        p_exam_id: examId,
        p_exam_version_id: examVersionId,
        p_original_name: fileName,
        p_sha256: hash,
        p_compressed_bytes: bytes.length,
        p_uncompressed_bytes: uncompressedBytes,
      }),
    },
    503,
    'package_reservation_unavailable',
  );
  if (!isRecord(reservation) || typeof reservation.result !== 'string') {
    throw new HttpError(502, 'supabase_invalid_response');
  }
  if (reservation.result === 'forbidden') {
    const code =
      reservation.code === 'exam_version_not_owned'
        ? 'exam_version_not_owned'
        : 'exam_not_owned';
    throw new HttpError(403, code);
  }
  if (reservation.result === 'conflict') {
    const code =
      reservation.code === 'package_hash_already_registered'
        ? 'package_hash_already_registered'
        : 'package_version_immutable';
    throw new HttpError(409, code);
  }
  if (reservation.result === 'quota_exceeded') {
    const retryAfter = parseMetadataSize(reservation.retry_after_seconds);
    if (retryAfter === null || retryAfter < 1) {
      throw new HttpError(502, 'supabase_invalid_response');
    }
    throw new HttpError(429, 'package_monthly_quota_exceeded', {
      'retry-after': String(retryAfter),
    });
  }
  if (reservation.result === 'capacity_reached') {
    throw new HttpError(503, 'package_capacity_reached');
  }
  if (
    reservation.result !== 'reserved' &&
    reservation.result !== 'existing'
  ) {
    throw new HttpError(502, 'supabase_invalid_response');
  }

  const metadata = reservation.file;
  if (
    !matchingPackage(metadata, expected, 'pending') &&
    !matchingPackage(metadata, expected, 'ready')
  ) {
    throw new HttpError(502, 'package_reservation_mismatch');
  }
  if (metadata.status === 'ready') {
    return jsonResponse(metadata, 200);
  }
  if (typeof metadata.id !== 'string' || !uuidPattern.test(metadata.id)) {
    throw new HttpError(502, 'package_reservation_mismatch');
  }

  await tursoExecute(
    options.fetcher,
    options.databaseUrl,
    options.tursoToken,
    `INSERT INTO content_packages
      (package_key, owner_id, exam_id, exam_version_id, original_name,
       sha256, compressed_bytes, uncompressed_bytes, data)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(package_key) DO NOTHING`,
    [
      textArgument(key),
      textArgument(ownerId),
      textArgument(examId),
      textArgument(examVersionId),
      textArgument(fileName),
      textArgument(hash),
      integerArgument(bytes.length),
      integerArgument(uncompressedBytes),
      blobArgument(bytes),
    ],
  );

  const packageId = metadata.id.toLowerCase();
  const updateQuery = new URLSearchParams({
    select: metadataColumns,
    id: `eq.${packageId}`,
    status: 'eq.pending',
  });
  const updateResponse = await requestJson(
    options.fetcher,
    restUrl(options.supabaseUrl, 'content_files', updateQuery),
    {
      method: 'PATCH',
      headers: {
        apikey: serviceRoleKey,
        authorization: `Bearer ${serviceRoleKey}`,
        'content-type': 'application/json',
        prefer: 'return=representation',
      },
      body: JSON.stringify({ status: 'ready' }),
    },
    502,
    'package_metadata_not_finalized',
  );
  if (
    Array.isArray(updateResponse) &&
    isRecord(updateResponse[0]) &&
    matchingPackage(updateResponse[0], expected)
  ) {
    return jsonResponse(
      updateResponse[0],
      reservation.result === 'reserved' ? 201 : 200,
    );
  }

  const currentQuery = new URLSearchParams({
    select: metadataColumns,
    id: `eq.${packageId}`,
    limit: '1',
  });
  const currentRows = await requestJson(
    options.fetcher,
    restUrl(options.supabaseUrl, 'content_files', currentQuery),
    {
      headers: {
        apikey: serviceRoleKey,
        authorization: `Bearer ${serviceRoleKey}`,
      },
    },
    502,
    'package_metadata_not_finalized',
  );
  if (
    Array.isArray(currentRows) &&
    isRecord(currentRows[0]) &&
    matchingPackage(currentRows[0], expected)
  ) {
    return jsonResponse(currentRows[0], 200);
  }
  throw new HttpError(502, 'package_metadata_not_finalized');
}

async function downloadPackage(
  request: Request,
  body: JsonRecord,
  options: {
    fetcher: typeof fetch;
    supabaseUrl: URL;
    apiKey: string;
    databaseUrl: URL;
    tursoToken: string;
  },
): Promise<Response> {
  const fileId = parseUuid(body.fileId, 'file_id');
  const suppliedAuthorization = request.headers.get('authorization');
  const suppliedToken = suppliedAuthorization?.replace(/^Bearer /i, '');
  const authorization =
    suppliedToken?.split('.').length === 3 && suppliedToken.length > 0
      ? suppliedAuthorization!
      : `Bearer ${options.apiKey}`;
  if (!/^Bearer \S+$/i.test(authorization)) {
    throw new HttpError(401, 'authentication_required');
  }
  const query = new URLSearchParams({
    select: metadataColumns,
    id: `eq.${fileId}`,
    status: 'eq.ready',
    limit: '1',
  });
  const rows = await requestJson(
    options.fetcher,
    restUrl(options.supabaseUrl, 'content_files', query),
    { headers: supabaseHeaders(options.apiKey, authorization) },
    401,
    'metadata_not_visible',
  );
  if (!Array.isArray(rows) || !isRecord(rows[0])) {
    throw new HttpError(404, 'package_not_found');
  }
  const metadata = rows[0];
  const ownerId =
    typeof metadata.owner_id === 'string' && uuidPattern.test(metadata.owner_id)
      ? metadata.owner_id.toLowerCase()
      : '';
  const examId =
    typeof metadata.exam_id === 'string' && uuidPattern.test(metadata.exam_id)
      ? metadata.exam_id.toLowerCase()
      : '';
  const examVersionId =
    typeof metadata.exam_version_id === 'string' &&
    uuidPattern.test(metadata.exam_version_id)
      ? metadata.exam_version_id.toLowerCase()
      : '';
  const hash = metadata.sha256;
  const fileName = metadata.original_name;
  const compressedBytes = parseMetadataSize(metadata.compressed_bytes);
  const uncompressedBytes = parseMetadataSize(metadata.uncompressed_bytes);
  if (
    metadata.provider !== 'turso' ||
    metadata.status !== 'ready' ||
    metadata.mime_type !== 'application/json' ||
    metadata.content_encoding !== 'gzip' ||
    !ownerId ||
    !examId ||
    !examVersionId ||
    typeof hash !== 'string' ||
    !sha256Pattern.test(hash) ||
    typeof fileName !== 'string' ||
    !packageNames.has(fileName) ||
    compressedBytes === null ||
    compressedBytes < 1 ||
    compressedBytes > maxCompressedBytes ||
    uncompressedBytes === null ||
    uncompressedBytes < 1 ||
    uncompressedBytes > maxUncompressedBytes
  ) {
    throw new HttpError(404, 'package_not_found');
  }
  const key = packageKey(ownerId, examId, examVersionId, hash);
  if (metadata.object_key !== key) throw new HttpError(404, 'package_not_found');

  const result = await tursoExecute(
    options.fetcher,
    options.databaseUrl,
    options.tursoToken,
    `SELECT package_key, owner_id, exam_id, exam_version_id, original_name,
            sha256, compressed_bytes, uncompressed_bytes, data
       FROM content_packages WHERE package_key = ? LIMIT 1`,
    [textArgument(key)],
  );
  if (!Array.isArray(result.rows) || result.rows.length !== 1) {
    throw new HttpError(404, 'package_not_found');
  }
  const stored = decodeTursoRow(result.rows[0]);
  if (
    !stored ||
    stored.packageKey !== key ||
    stored.ownerId !== ownerId ||
    stored.examId !== examId ||
    stored.examVersionId !== examVersionId ||
    stored.originalName !== fileName ||
    stored.sha256 !== hash ||
    stored.compressedBytes !== compressedBytes ||
    stored.uncompressedBytes !== uncompressedBytes
  ) {
    throw new HttpError(502, 'package_storage_mismatch');
  }
  let bytes: Uint8Array;
  try {
    const binary = atob(stored.blob as string);
    bytes = Uint8Array.from(binary, (character) => character.charCodeAt(0));
  } catch {
    throw new HttpError(502, 'package_storage_corrupt');
  }
  const actualHash = Array.from(
    new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)),
    (byte) => byte.toString(16).padStart(2, '0'),
  ).join('');
  if (bytes.length !== compressedBytes || actualHash !== hash) {
    throw new HttpError(502, 'package_storage_corrupt');
  }
  return new Response(bytes, {
    status: 200,
    headers: {
      'content-type': 'application/octet-stream',
      'content-length': String(bytes.length),
      'cache-control': 'private, no-store',
    },
  });
}

export function createHandler({ env, fetcher = fetch }: HandlerOptions) {
  return async (request: Request): Promise<Response> => {
    const origin = request.headers.get('origin');
    if (origin && !originAllowed(origin)) {
      return jsonResponse({ error: 'origin_not_allowed' }, 403);
    }
    const cors = corsHeaders(origin);
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: cors });
    }
    if (request.method !== 'POST') {
      return jsonResponse({ error: 'method_not_allowed' }, 405, cors);
    }
    try {
      const supabaseUrl = parseUrl(requiredEnv(env, 'SUPABASE_URL'), true);
      const apiKey =
        env.get('SUPABASE_ANON_KEY')?.trim() ||
        env.get('SUPABASE_PUBLISHABLE_KEY')?.trim();
      if (!apiKey) throw new HttpError(503, 'service_not_configured');
      const databaseUrl = parseUrl(requiredEnv(env, 'TURSO_DATABASE_URL'));
      const tursoToken = requiredEnv(env, 'TURSO_AUTH_TOKEN');
      const requestBytes = await readLimitedBody(request);
      let body: unknown;
      try {
        body = JSON.parse(
          new TextDecoder('utf-8', { fatal: true }).decode(requestBytes),
        );
      } catch {
        throw new HttpError(400, 'invalid_request_json');
      }
      if (!isRecord(body)) throw new HttpError(400, 'invalid_request');
      const options = {
        env,
        fetcher,
        supabaseUrl,
        apiKey,
        databaseUrl,
        tursoToken,
      };
      if (body.action === 'upload') {
        const response = await uploadPackage(request, body, options);
        for (const [name, value] of Object.entries(cors)) {
          response.headers.set(name, value);
        }
        return response;
      }
      if (body.action === 'download') {
        const response = await downloadPackage(request, body, options);
        for (const [name, value] of Object.entries(cors)) {
          response.headers.set(name, value);
        }
        return response;
      }
      throw new HttpError(400, 'invalid_action');
    } catch (error) {
      if (error instanceof HttpError) {
        return jsonResponse(
          { error: error.code },
          error.status,
          { ...cors, ...error.headers },
        );
      }
      console.error(
        '[turso-packages] request failed',
        error instanceof Error ? error.name : 'unknown',
      );
      return jsonResponse({ error: 'internal_error' }, 500, cors);
    }
  };
}
