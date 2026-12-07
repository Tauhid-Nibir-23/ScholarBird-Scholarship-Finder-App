/**
 * ScholarBird Secure Gemini Developer API Proxy (Cloudflare Workers)
 *
 * Security Invariants:
 *  - Holds GEMINI_API_KEY strictly in Worker Secrets (never sent to clients or logged).
 *  - Verifies Firebase Auth ID tokens cryptographically using Google's official
 *    X.509 signing certificates, respecting HTTP Cache-Control / Expires headers.
 *  - Enforces Pro / Staff entitlement using the verified user's Firebase ID token
 *    against Firestore REST API under Firestore Security Rules (fail-closed).
 *  - Applies strict CORS, request-size, MIME, model-allowlist, and per-isolate
 *    sliding-window abuse limits (note: free-tier in-memory limits reset per Worker
 *    isolate and are NOT global across edge locations).
 */

export const FIREBASE_CERTS_URL =
  'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';
export const GEMINI_API_BASE =
  'https://generativelanguage.googleapis.com/v1beta/models';
export const FIRESTORE_REST_BASE = 'https://firestore.googleapis.com/v1';

export const DEFAULT_ALLOWED_MODELS = [
  'gemini-3.8-flash',
  'gemini-3.8-flash-lite',
];
export const DEFAULT_UPSTREAM_TIMEOUT_MS = 25000;
export const ALLOWED_RESPONSE_MIMES = new Set(['', 'text/plain', 'application/json']);
export const ALLOWED_IMAGE_MIMES = new Set(['image/jpeg', 'image/png', 'image/webp']);
export const MAX_BODY_BYTES = 64 * 1024; // 64 KB hard text request body limit
export const MAX_MULTIMODAL_BODY_BYTES = 4 * 1024 * 1024; // 4 MB limit when scanning flyer images
export const MAX_PROMPT_CHARS = 32000;
export const MAX_SYSTEM_CHARS = 16000;
export const USER_RATE_LIMIT_MAX_PER_MIN = 20;
export const IP_RATE_LIMIT_MAX_PER_MIN = 40;
export const RATE_LIMIT_WINDOW_MS = 60 * 1000;

const CLOCK_SKEW_SECONDS = 60;

// Isolate-scoped caches (per Cloudflare Worker isolate).
let certCache = {
  expiresAtMs: 0,
  keysByKid: new Map(),
};
const userRateMap = new Map();
const ipRateMap = new Map();

export function resetWorkerCachesForTesting() {
  certCache = { expiresAtMs: 0, keysByKid: new Map() };
  userRateMap.clear();
  ipRateMap.clear();
}

export function sanitizeMessage(raw) {
  return String(raw || 'Internal server error')
    .replace(/([?&]key=)[^&\s]+/gi, '$1[REDACTED]')
    .replace(/(Bearer\s+)[A-Za-z0-9\-._~+/]+=*/gi, '$1[REDACTED]')
    .replace(/\beyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{6,}/g, '[REDACTED_JWT]')
    .replace(/AIza[0-9A-Za-z\-_]{10,}/g, '[REDACTED]')
    .slice(0, 320);
}

function parseAllowedOrigins(env) {
  const configured = String(
    env?.ALLOWED_ORIGINS ||
      'https://scholarbird-6b7f3.web.app,https://scholarbird-6b7f3.firebaseapp.com',
  )
    .split(',')
    .map((o) => o.trim())
    .filter(Boolean);
  return new Set(configured);
}

function isLocalhostOrigin(origin) {
  try {
    const u = new URL(origin);
    return (
      (u.protocol === 'http:' || u.protocol === 'https:') &&
      (u.hostname === 'localhost' || u.hostname === '127.0.0.1')
    );
  } catch {
    return false;
  }
}

export function isOriginAllowed(origin, env) {
  if (!origin) return true; // Non-browser native clients (Mobile/Desktop) omit Origin.
  const allowed = parseAllowedOrigins(env);
  if (allowed.has(origin)) return true;
  if (String(env?.ALLOW_LOCALHOST_ORIGINS || '').toLowerCase() === 'true') {
    return isLocalhostOrigin(origin);
  }
  return false;
}

function corsHeaders(origin) {
  const headers = {
    Vary: 'Origin',
    'X-Content-Type-Options': 'nosniff',
    'Cache-Control': 'no-store',
  };
  if (origin) {
    headers['Access-Control-Allow-Origin'] = origin;
    headers['Access-Control-Allow-Methods'] = 'POST, OPTIONS';
    headers['Access-Control-Allow-Headers'] = 'Authorization, Content-Type, Accept';
    headers['Access-Control-Max-Age'] = '3600';
  }
  return headers;
}

function jsonResponse(status, body, origin, extraHeaders = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      ...corsHeaders(origin),
      ...extraHeaders,
    },
  });
}

function base64UrlToUint8Array(b64u) {
  if (typeof b64u !== 'string' || !/^[A-Za-z0-9\-_]+$/.test(b64u)) {
    throw new Error('Malformed base64url segment');
  }
  const pad = '='.repeat((4 - (b64u.length % 4)) % 4);
  const b64 = b64u.replace(/-/g, '+').replace(/_/g, '/') + pad;
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

function decodeJwtSegmentJson(b64u) {
  const bytes = base64UrlToUint8Array(b64u);
  const text = new TextDecoder().decode(bytes);
  const parsed = JSON.parse(text);
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new Error('JWT segment is not an object');
  }
  return parsed;
}

function pemToDerBytes(pem) {
  const clean = String(pem || '')
    .replace(/-----BEGIN CERTIFICATE-----/g, '')
    .replace(/-----END CERTIFICATE-----/g, '')
    .replace(/\s+/g, '');
  const bin = atob(clean);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes;
}

function readDerElement(bytes, offset) {
  if (offset >= bytes.length) throw new Error('Unexpected end of DER');
  const tag = bytes[offset];
  let lenByte = bytes[offset + 1];
  let headerLen = 2;
  let length = 0;
  if ((lenByte & 0x80) === 0) {
    length = lenByte;
  } else {
    const numOctets = lenByte & 0x7f;
    if (numOctets === 0 || numOctets > 4 || offset + 2 + numOctets > bytes.length) {
      throw new Error('Invalid DER length');
    }
    for (let i = 0; i < numOctets; i++) {
      length = (length << 8) | bytes[offset + 2 + i];
    }
    headerLen = 2 + numOctets;
  }
  const valueStart = offset + headerLen;
  const end = valueStart + length;
  if (end > bytes.length) throw new Error('Truncated DER element');
  return { tag, start: offset, valueStart, end };
}

/**
 * Extracts SubjectPublicKeyInfo (SPKI) DER slice from an X.509 certificate PEM
 * so Cloudflare Workers / WebCrypto `crypto.subtle.importKey('spki', ...)` can
 * verify Firebase ID tokens without third-party dependencies.
 */
export function extractSpkiFromX509Pem(pem) {
  const der = pemToDerBytes(pem);
  const certSeq = readDerElement(der, 0);
  if (certSeq.tag !== 0x30) throw new Error('Invalid X.509 Certificate SEQUENCE');
  const tbsSeq = readDerElement(der, certSeq.valueStart);
  if (tbsSeq.tag !== 0x30) throw new Error('Invalid X.509 TBSCertificate SEQUENCE');

  let pos = tbsSeq.valueStart;
  const first = readDerElement(der, pos);
  if (first.tag === 0xa0) {
    // Optional explicit [0] version tag.
    pos = first.end;
  }
  // Skip: serialNumber, signature, issuer, validity, subject (5 ASN.1 fields).
  for (let i = 0; i < 5; i++) {
    const field = readDerElement(der, pos);
    pos = field.end;
  }
  const spki = readDerElement(der, pos);
  if (spki.tag !== 0x30) throw new Error('Invalid SubjectPublicKeyInfo SEQUENCE');
  return der.slice(spki.start, spki.end);
}

export function computeCertCacheExpiryMs(headers, nowMs) {
  const cacheControl = String(headers?.get?.('cache-control') || '');
  const maxAgeMatch = cacheControl.match(/max-age\s*=\s*(\d+)/i);
  if (maxAgeMatch) {
    const maxAgeSec = Number(maxAgeMatch[1]);
    const ageMatch = String(headers?.get?.('age') || '').match(/^(\d+)/);
    const ageSec = ageMatch ? Number(ageMatch[1]) : 0;
    const ttlSec = Math.max(0, maxAgeSec - ageSec);
    return nowMs + ttlSec * 1000;
  }
  const expiresHeader = headers?.get?.('expires');
  if (expiresHeader) {
    const parsedMs = Date.parse(expiresHeader);
    if (Number.isFinite(parsedMs)) {
      return parsedMs;
    }
  }
  // Safe conservative default if headers omit freshness directives.
  return nowMs + 300 * 1000;
}

async function loadFirebaseSigningKeys({ fetchFn, certsUrl, nowMs }) {
  if (certCache.keysByKid.size > 0 && nowMs < certCache.expiresAtMs) {
    return certCache.keysByKid;
  }

  const res = await fetchFn(certsUrl, { method: 'GET' });
  if (!res.ok) {
    throw new Error(`Unable to fetch Firebase signing certificates (${res.status})`);
  }
  const rawCerts = await res.json();
  if (!rawCerts || typeof rawCerts !== 'object' || Array.isArray(rawCerts)) {
    throw new Error('Malformed Firebase signing certificates response');
  }

  const keysByKid = new Map();
  for (const [kid, pem] of Object.entries(rawCerts)) {
    if (typeof pem !== 'string' || !pem.includes('BEGIN CERTIFICATE')) continue;
    const spki = extractSpkiFromX509Pem(pem);
    const cryptoKey = await crypto.subtle.importKey(
      'spki',
      spki,
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
      false,
      ['verify'],
    );
    keysByKid.set(kid, cryptoKey);
  }
  if (keysByKid.size === 0) {
    throw new Error('No valid Firebase signing keys found');
  }

  certCache = {
    expiresAtMs: computeCertCacheExpiryMs(res.headers, nowMs),
    keysByKid,
  };
  return keysByKid;
}

export async function verifyFirebaseIdToken(
  token,
  { projectId, fetchFn = fetch, certsUrl = FIREBASE_CERTS_URL, nowMs = Date.now() },
) {
  const parts = String(token || '').split('.');
  if (parts.length !== 3) {
    throw new AuthError('Invalid Firebase ID token format.');
  }
  const [headerB64, payloadB64, sigB64] = parts;

  let header;
  let payload;
  let signatureBytes;
  try {
    header = decodeJwtSegmentJson(headerB64);
    payload = decodeJwtSegmentJson(payloadB64);
    signatureBytes = base64UrlToUint8Array(sigB64);
  } catch {
    throw new AuthError('Malformed Firebase ID token encoding.');
  }

  if (header.alg !== 'RS256') {
    throw new AuthError('Unsupported token signing algorithm.');
  }
  if (typeof header.kid !== 'string' || !header.kid.trim()) {
    throw new AuthError('Token missing signing key identifier (kid).');
  }

  const keysByKid = await loadFirebaseSigningKeys({ fetchFn, certsUrl, nowMs });
  const key = keysByKid.get(header.kid);
  if (!key) {
    throw new AuthError('Unknown Firebase signing certificate (kid).');
  }

  const signedBytes = new TextEncoder().encode(`${headerB64}.${payloadB64}`);
  const validSig = await crypto.subtle.verify(
    { name: 'RSASSA-PKCS1-v1_5' },
    key,
    signatureBytes,
    signedBytes,
  );
  if (!validSig) {
    throw new AuthError('Invalid Firebase ID token signature.');
  }

  const nowSec = Math.floor(nowMs / 1000);
  const expectedIssuer = `https://securetoken.google.com/${projectId}`;
  if (payload.iss !== expectedIssuer) {
    throw new AuthError('Token issuer mismatch.');
  }
  if (payload.aud !== projectId) {
    throw new AuthError('Token audience mismatch.');
  }
  if (typeof payload.exp !== 'number' || !Number.isFinite(payload.exp) || payload.exp <= nowSec) {
    throw new AuthError('Firebase ID token has expired.');
  }
  if (
    typeof payload.iat !== 'number' ||
    !Number.isFinite(payload.iat) ||
    payload.iat <= 0 ||
    payload.iat > nowSec + CLOCK_SKEW_SECONDS
  ) {
    throw new AuthError('Token issued-at timestamp (iat) is invalid.');
  }
  if (
    payload.auth_time !== undefined &&
    (typeof payload.auth_time !== 'number' ||
      !Number.isFinite(payload.auth_time) ||
      payload.auth_time > nowSec + CLOCK_SKEW_SECONDS)
  ) {
    throw new AuthError('Token auth_time is invalid.');
  }
  if (
    typeof payload.sub !== 'string' ||
    !payload.sub.trim() ||
    payload.sub.length > 128 ||
    (payload.user_id !== undefined && payload.user_id !== payload.sub)
  ) {
    throw new AuthError('Token subject (sub) is invalid.');
  }

  return {
    uid: payload.sub.trim(),
    email: typeof payload.email === 'string' ? payload.email : '',
    claims: payload,
  };
}

class AuthError extends Error {
  constructor(message, status = 401) {
    super(message);
    this.status = status;
  }
}

class EntitlementError extends Error {
  constructor(message, status = 403) {
    super(message);
    this.status = status;
  }
}

function parseFirestoreScalar(fieldObj) {
  if (!fieldObj || typeof fieldObj !== 'object' || Array.isArray(fieldObj)) {
    return { kind: 'malformed' };
  }
  if ('nullValue' in fieldObj) return { kind: 'null', value: null };
  if ('booleanValue' in fieldObj && typeof fieldObj.booleanValue === 'boolean') {
    return { kind: 'boolean', value: fieldObj.booleanValue };
  }
  if ('stringValue' in fieldObj && typeof fieldObj.stringValue === 'string') {
    return { kind: 'string', value: fieldObj.stringValue };
  }
  if ('timestampValue' in fieldObj && typeof fieldObj.timestampValue === 'string') {
    return { kind: 'timestamp', value: fieldObj.timestampValue };
  }
  return { kind: 'malformed' };
}

/**
 * Verifies user entitlement server-side by querying the authenticated user's own
 * Firestore document (`users/{uid}`) using their verified Firebase ID token under
 * existing Firestore Security Rules. Fails closed on missing doc, denied read,
 * suspended/banned flags, or malformed/expired subscription fields.
 */
export async function verifyUserProEntitlement({
  uid,
  idToken,
  projectId,
  fetchFn = fetch,
  nowMs = Date.now(),
}) {
  const url = `${FIRESTORE_REST_BASE}/projects/${encodeURIComponent(
    projectId,
  )}/databases/(default)/documents/users/${encodeURIComponent(uid)}`;

  let res;
  try {
    res = await fetchFn(url, {
      method: 'GET',
      headers: { Authorization: `Bearer ${idToken}` },
    });
  } catch {
    throw new EntitlementError('Unable to verify membership status right now.', 503);
  }

  if (res.status === 401 || res.status === 403) {
    throw new EntitlementError('Firestore denied membership verification.', 403);
  }
  if (res.status === 404) {
    throw new EntitlementError('User profile not found for entitlement verification.', 403);
  }
  if (!res.ok) {
    throw new EntitlementError('Membership verification service unavailable.', 503);
  }

  let doc;
  try {
    doc = await res.json();
  } catch {
    throw new EntitlementError('Malformed entitlement record from Firestore.', 403);
  }

  const fields = doc?.fields;
  if (!fields || typeof fields !== 'object' || Array.isArray(fields)) {
    throw new EntitlementError('Malformed user document fields.', 403);
  }

  if (fields.suspended !== undefined) {
    const parsed = parseFirestoreScalar(fields.suspended);
    if (parsed.kind === 'malformed' || (parsed.kind !== 'null' && parsed.kind !== 'boolean')) {
      throw new EntitlementError('Malformed suspended status field.', 403);
    }
    if (parsed.value === true) {
      throw new EntitlementError('Account is suspended.', 403);
    }
  }

  if (fields.isBanned !== undefined) {
    const parsed = parseFirestoreScalar(fields.isBanned);
    if (parsed.kind === 'malformed' || (parsed.kind !== 'null' && parsed.kind !== 'boolean')) {
      throw new EntitlementError('Malformed ban status field.', 403);
    }
    if (parsed.value === true) {
      throw new EntitlementError('Account is banned.', 403);
    }
  }

  if (fields.role !== undefined) {
    const roleParsed = parseFirestoreScalar(fields.role);
    if (roleParsed.kind === 'malformed' || (roleParsed.kind !== 'null' && roleParsed.kind !== 'string')) {
      throw new EntitlementError('Malformed user role field.', 403);
    }
    const role = String(roleParsed.value || '').trim().toLowerCase();
    if (role === 'admin' || role === 'moderator') {
      return { entitled: true, tier: role };
    }
  }

  if (fields.subscriptionStatus === undefined) {
    throw new EntitlementError('Active Pro membership is required for AI features.', 403);
  }
  const subParsed = parseFirestoreScalar(fields.subscriptionStatus);
  if (subParsed.kind !== 'string') {
    throw new EntitlementError('Malformed subscriptionStatus field.', 403);
  }
  if (subParsed.value.trim().toLowerCase() !== 'premium') {
    throw new EntitlementError('Active Pro membership is required for AI features.', 403);
  }

  if (fields.subscriptionExpiry !== undefined) {
    const expParsed = parseFirestoreScalar(fields.subscriptionExpiry);
    if (expParsed.kind === 'malformed') {
      throw new EntitlementError('Malformed subscriptionExpiry field.', 403);
    }
    if (expParsed.kind !== 'null') {
      if (expParsed.kind !== 'timestamp' && expParsed.kind !== 'string') {
        throw new EntitlementError('Invalid subscriptionExpiry value type.', 403);
      }
      const expMs = Date.parse(expParsed.value);
      if (!Number.isFinite(expMs)) {
        throw new EntitlementError('Unparseable subscriptionExpiry timestamp.', 403);
      }
      if (expMs <= nowMs) {
        throw new EntitlementError('Your Pro membership has expired.', 403);
      }
    }
  }

  return { entitled: true, tier: 'premium' };
}

function consumeRateToken(map, key, limit, nowMs) {
  const rec = map.get(key);
  if (!rec || nowMs - rec.windowStartMs >= RATE_LIMIT_WINDOW_MS) {
    map.set(key, { windowStartMs: nowMs, count: 1 });
    return { allowed: true, retryAfterSec: 0 };
  }
  if (rec.count >= limit) {
    const retryAfterSec = Math.max(
      1,
      Math.ceil((rec.windowStartMs + RATE_LIMIT_WINDOW_MS - nowMs) / 1000),
    );
    return { allowed: false, retryAfterSec };
  }
  rec.count += 1;
  return { allowed: true, retryAfterSec: 0 };
}

async function readBoundedJsonBody(request) {
  const clHeader = request.headers.get('content-length');
  if (clHeader !== null) {
    const declared = Number(clHeader);
    if (Number.isFinite(declared) && declared > MAX_MULTIMODAL_BODY_BYTES) {
      return { errorStatus: 413, error: 'Request payload exceeds 4 MB limit.' };
    }
  }
  if (!request.body) {
    return { errorStatus: 400, error: 'Request body is required.' };
  }

  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > MAX_MULTIMODAL_BODY_BYTES) {
      try {
        await reader.cancel();
      } catch {
        // Ignore cancel errors after size threshold trip.
      }
      return { errorStatus: 413, error: 'Request payload exceeds 4 MB limit.' };
    }
    chunks.push(value);
  }

  const merged = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }

  try {
    const parsed = JSON.parse(new TextDecoder().decode(merged));
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return { errorStatus: 400, error: 'JSON body must be an object.' };
    }
    const hasImage = typeof parsed.imageBase64 === 'string' && parsed.imageBase64.trim().length > 0;
    if (!hasImage && total > MAX_BODY_BYTES) {
      return { errorStatus: 413, error: 'Request payload exceeds 64 KB limit.' };
    }
    return { data: parsed };
  } catch {
    return { errorStatus: 400, error: 'Invalid JSON request payload.' };
  }
}

function getAllowedModels(env) {
  const primary = String(env?.GEMINI_MODEL || 'gemini-3.8-flash').trim();
  const fallbacks = String(env?.GEMINI_FALLBACK_MODELS || 'gemini-3.8-flash-lite')
    .split(',')
    .map((m) => m.trim())
    .filter(Boolean);
  const all = new Set([...DEFAULT_ALLOWED_MODELS, primary, ...fallbacks]);
  return { primary, fallbacks, allowedSet: all };
}

function isModelCompatibilityFailure(status, errorMessage) {
  const msg = String(errorMessage || '').toLowerCase();
  if (status === 404) return true;
  if (status === 400) {
    return (
      msg.includes('no longer available') ||
      msg.includes('not found') ||
      msg.includes('deprecated') ||
      msg.includes('not supported for generatecontent') ||
      msg.includes('unknown model')
    );
  }
  return false;
}

function mapGeminiHttpError(status, upstreamMessage) {
  const clean = sanitizeMessage(upstreamMessage || `Upstream HTTP ${status}`);
  switch (status) {
    case 400:
      return { status: 400, error: `Invalid Gemini request: ${clean}` };
    case 401:
      return {
        status: 502,
        error: 'Gemini API key authentication failed on server proxy.',
      };
    case 403:
      return {
        status: 502,
        error: 'Gemini API access forbidden on server proxy.',
      };
    case 404:
      return {
        status: 502,
        error: `Configured Gemini model unavailable: ${clean}`,
      };
    case 429:
      return {
        status: 429,
        error: 'Gemini quota or rate limit reached. Please retry shortly.',
      };
    default:
      return {
        status: status >= 500 ? 502 : 400,
        error: `Gemini upstream error (${status}): ${clean}`,
      };
  }
}

function buildGeminiPayload({
  prompt,
  systemInstruction,
  responseMimeType,
  imageBase64,
  imageMimeType,
}) {
  const parts = [{ text: prompt }];
  if (imageBase64) {
    parts.push({
      inlineData: {
        mimeType: imageMimeType || 'image/jpeg',
        data: imageBase64,
      },
    });
  }
  const body = {
    contents: [
      {
        role: 'user',
        parts,
      },
    ],
  };
  if (systemInstruction) {
    body.systemInstruction = {
      parts: [{ text: systemInstruction }],
    };
  }
  if (responseMimeType) {
    body.generationConfig = { responseMimeType };
  }
  return body;
}

function extractTextFromGeminiPayload(payload) {
  const parts = payload?.candidates?.[0]?.content?.parts || [];
  return parts
    .map((p) => (typeof p?.text === 'string' ? p.text : ''))
    .join('');
}

function createSsePassThroughStream(upstreamBody, modelUsed) {
  const decoder = new TextDecoder();
  const encoder = new TextEncoder();
  let buffer = '';

  const transform = new TransformStream({
    transform(chunk, controller) {
      buffer += decoder.decode(chunk, { stream: true });
      const lines = buffer.split(/\r?\n/);
      buffer = lines.pop() ?? '';

      for (const line of lines) {
        const trimmed = line.trim();
        if (!trimmed || !trimmed.startsWith('data:')) continue;
        const rawJson = trimmed.slice(5).trim();
        if (!rawJson || rawJson === '[DONE]') continue;
        try {
          const parsed = JSON.parse(rawJson);
          const text = extractTextFromGeminiPayload(parsed);
          if (text) {
            controller.enqueue(
              encoder.encode(`data: ${JSON.stringify({ text, model: modelUsed })}\n\n`),
            );
          }
        } catch {
          // Ignore partial or non-JSON keepalive lines.
        }
      }
    },
    flush(controller) {
      const tail = buffer.trim();
      if (tail.startsWith('data:')) {
        const rawJson = tail.slice(5).trim();
        if (rawJson && rawJson !== '[DONE]') {
          try {
            const parsed = JSON.parse(rawJson);
            const text = extractTextFromGeminiPayload(parsed);
            if (text) {
              controller.enqueue(
                encoder.encode(`data: ${JSON.stringify({ text, model: modelUsed })}\n\n`),
              );
            }
          } catch {
            // Ignore malformed trailing chunk.
          }
        }
      }
      controller.enqueue(encoder.encode('data: [DONE]\n\n'));
    },
  });

  return upstreamBody.pipeThrough(transform);
}

export async function handleProxyRequest(
  request,
  env,
  {
    fetchFn = fetch,
    nowMs = Date.now(),
    certsUrl = FIREBASE_CERTS_URL,
    upstreamTimeoutMs = DEFAULT_UPSTREAM_TIMEOUT_MS,
  } = {},
) {
  const origin = request.headers.get('origin') || '';
  if (!isOriginAllowed(origin, env)) {
    return jsonResponse(403, { ok: false, error: 'Origin not allowed.' }, '');
  }

  if (request.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: corsHeaders(origin) });
  }

  if (request.method !== 'POST') {
    return jsonResponse(405, { ok: false, error: 'Method not allowed. Use POST.' }, origin);
  }

  const contentType = String(request.headers.get('content-type') || '').toLowerCase();
  if (!contentType.startsWith('application/json')) {
    return jsonResponse(
      415,
      { ok: false, error: 'Content-Type must be application/json.' },
      origin,
    );
  }

  const apiKey = String(env?.GEMINI_API_KEY || '').trim();
  if (!apiKey || apiKey === 'YOUR_KEY') {
    return jsonResponse(
      503,
      { ok: false, error: 'Gemini proxy is not configured on the server.' },
      origin,
    );
  }

  const authHeader = String(request.headers.get('authorization') || '');
  const bearerMatch = authHeader.match(/^Bearer\s+(\S+)$/i);
  if (!bearerMatch) {
    return jsonResponse(
      401,
      { ok: false, error: 'Missing Authorization: Bearer Firebase ID token.' },
      origin,
    );
  }
  const idToken = bearerMatch[1];
  const projectId = String(env?.FIREBASE_PROJECT_ID || 'scholarbird-6b7f3').trim();

  let verifiedUser;
  try {
    verifiedUser = await verifyFirebaseIdToken(idToken, {
      projectId,
      fetchFn,
      certsUrl,
      nowMs,
    });
  } catch (err) {
    return jsonResponse(401, { ok: false, error: sanitizeMessage(err.message) }, origin);
  }

  const bodyResult = await readBoundedJsonBody(request);
  if (bodyResult.errorStatus) {
    return jsonResponse(
      bodyResult.errorStatus,
      { ok: false, error: bodyResult.error },
      origin,
    );
  }
  const data = bodyResult.data;

  const prompt = typeof data.prompt === 'string' ? data.prompt.trim() : '';
  if (!prompt) {
    return jsonResponse(400, { ok: false, error: 'A non-empty prompt string is required.' }, origin);
  }
  if (prompt.length > MAX_PROMPT_CHARS) {
    return jsonResponse(
      400,
      { ok: false, error: `Prompt exceeds ${MAX_PROMPT_CHARS} character limit.` },
      origin,
    );
  }

  const systemInstruction =
    typeof data.systemInstruction === 'string' ? data.systemInstruction.trim() : '';
  if (systemInstruction.length > MAX_SYSTEM_CHARS) {
    return jsonResponse(
      400,
      { ok: false, error: `systemInstruction exceeds ${MAX_SYSTEM_CHARS} character limit.` },
      origin,
    );
  }

  const responseMimeType =
    data.responseMimeType === undefined || data.responseMimeType === null
      ? ''
      : String(data.responseMimeType).trim();
  if (!ALLOWED_RESPONSE_MIMES.has(responseMimeType)) {
    return jsonResponse(
      400,
      { ok: false, error: 'Unsupported responseMimeType.' },
      origin,
    );
  }

  const { primary, fallbacks, allowedSet } = getAllowedModels(env);
  const requestedModel =
    data.model === undefined || data.model === null ? primary : String(data.model).trim();
  if (!allowedSet.has(requestedModel)) {
    return jsonResponse(
      400,
      { ok: false, error: `Unsupported model '${requestedModel}'.` },
      origin,
    );
  }

  const requirePro =
    String(env?.REQUIRE_PRO_ENTITLEMENT ?? 'true').toLowerCase() !== 'false';
  if (requirePro) {
    try {
      await verifyUserProEntitlement({
        uid: verifiedUser.uid,
        idToken,
        projectId,
        fetchFn,
        nowMs,
      });
    } catch (err) {
      return jsonResponse(
        err.status || 403,
        { ok: false, error: sanitizeMessage(err.message) },
        origin,
      );
    }
  }

  // Per-isolate abuse guard (not a global store across Cloudflare edge instances).
  const clientIp = String(
    request.headers.get('cf-connecting-ip') ||
      request.headers.get('x-forwarded-for') ||
      'unknown',
  )
    .split(',')[0]
    .trim();
  const userQuota = consumeRateToken(
    userRateMap,
    verifiedUser.uid,
    USER_RATE_LIMIT_MAX_PER_MIN,
    nowMs,
  );
  if (!userQuota.allowed) {
    return jsonResponse(
      429,
      { ok: false, error: 'Rate limit exceeded for user. Please wait briefly.' },
      origin,
      { 'Retry-After': String(userQuota.retryAfterSec) },
    );
  }
  const ipQuota = consumeRateToken(ipRateMap, clientIp, IP_RATE_LIMIT_MAX_PER_MIN, nowMs);
  if (!ipQuota.allowed) {
    return jsonResponse(
      429,
      { ok: false, error: 'Rate limit exceeded for client IP. Please wait briefly.' },
      origin,
      { 'Retry-After': String(ipQuota.retryAfterSec) },
    );
  }

  const streamRequested = data.stream === true;
  const imageBase64 = typeof data.imageBase64 === 'string' ? data.imageBase64.trim() : '';
  const imageMimeType = String(data.imageMimeType || 'image/jpeg').trim().toLowerCase();
  if (imageBase64 && !ALLOWED_IMAGE_MIMES.has(imageMimeType)) {
    return jsonResponse(
      400,
      { ok: false, error: 'Unsupported imageMimeType.' },
      origin,
    );
  }
  const candidateModels =
    data.model !== undefined && data.model !== null
      ? [requestedModel]
      : [primary, ...fallbacks.filter((m) => m !== primary)];
  const geminiBody = buildGeminiPayload({
    prompt,
    systemInstruction,
    responseMimeType,
    imageBase64,
    imageMimeType,
  });

  const startedAt = Date.now();
  let lastMappedError = { status: 502, error: 'Gemini request failed.' };

  for (let i = 0; i < candidateModels.length; i++) {
    const model = candidateModels[i];
    const action = streamRequested ? 'streamGenerateContent?alt=sse' : 'generateContent';
    const upstreamUrl = `${GEMINI_API_BASE}/${encodeURIComponent(model)}:${action}`;

    const abortController = new AbortController();
    const timeoutMs =
      typeof upstreamTimeoutMs === 'number' && upstreamTimeoutMs > 0
        ? upstreamTimeoutMs
        : DEFAULT_UPSTREAM_TIMEOUT_MS;
    const timeoutHandle = setTimeout(() => abortController.abort(), timeoutMs);
    let timerCleared = false;
    const clearUpstreamTimer = () => {
      if (!timerCleared) {
        timerCleared = true;
        clearTimeout(timeoutHandle);
      }
    };

    let upstreamRes;
    try {
      upstreamRes = await fetchFn(upstreamUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': apiKey,
        },
        body: JSON.stringify(geminiBody),
        signal: abortController.signal,
      });
    } catch (err) {
      clearUpstreamTimer();
      if (abortController.signal.aborted || err?.name === 'AbortError') {
        return jsonResponse(
          504,
          { ok: false, error: 'Gemini upstream request timed out. Please retry shortly.' },
          origin,
        );
      }
      return jsonResponse(
        502,
        { ok: false, error: 'Could not reach Gemini Developer API upstream.' },
        origin,
      );
    }

    if (!upstreamRes.ok) {
      let errJson = {};
      try {
        errJson = await upstreamRes.json().catch(() => ({}));
      } finally {
        clearUpstreamTimer();
      }
      const errMsg = errJson?.error?.message || `HTTP ${upstreamRes.status}`;
      lastMappedError = mapGeminiHttpError(upstreamRes.status, errMsg);

      // Strict policy: NEVER fall back to another model on auth (401/403),
      // rate limit/quota/billing (429), timeouts, generic bad requests, or 5xx.
      if (isModelCompatibilityFailure(upstreamRes.status, errMsg) && i + 1 < candidateModels.length) {
        continue;
      }
      return jsonResponse(
        lastMappedError.status,
        { ok: false, error: lastMappedError.error },
        origin,
      );
    }

    if (streamRequested) {
      // Clear connect/header timeout once streaming headers succeed so long SSE
      // responses are never aborted mid-stream immediately after headers arrive.
      clearUpstreamTimer();
      if (!upstreamRes.body) {
        return jsonResponse(
          502,
          { ok: false, error: 'Gemini streaming response body was empty.' },
          origin,
        );
      }
      return new Response(createSsePassThroughStream(upstreamRes.body, model), {
        status: 200,
        headers: {
          'Content-Type': 'text/event-stream; charset=utf-8',
          'Cache-Control': 'no-cache, no-store',
          ...corsHeaders(origin),
        },
      });
    }

    let payload;
    try {
      payload = await upstreamRes.json();
    } catch (err) {
      if (abortController.signal.aborted || err?.name === 'AbortError') {
        return jsonResponse(
          504,
          { ok: false, error: 'Gemini upstream response timed out. Please retry shortly.' },
          origin,
        );
      }
      payload = {};
    } finally {
      clearUpstreamTimer();
    }
    const text = extractTextFromGeminiPayload(payload);
    return jsonResponse(
      200,
      {
        ok: true,
        text,
        model,
        latencyMs: Date.now() - startedAt,
      },
      origin,
    );
  }

  return jsonResponse(
    lastMappedError.status,
    { ok: false, error: lastMappedError.error },
    origin,
  );
}

export default {
  fetch: (request, env) => handleProxyRequest(request, env),
};
