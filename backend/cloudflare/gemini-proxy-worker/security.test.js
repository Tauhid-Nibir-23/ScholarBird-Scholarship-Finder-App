import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import test from 'node:test';

import {
  FIREBASE_CERTS_URL,
  FIRESTORE_REST_BASE,
  GEMINI_API_BASE,
  extractPageImageCandidates,
  handleProxyRequest,
  resetWorkerCachesForTesting,
  validateExternalHttpUrl,
} from './src/index.js';

function encodeDerLength(len) {
  if (len < 0x80) return Buffer.from([len]);
  if (len <= 0xff) return Buffer.from([0x81, len]);
  return Buffer.from([0x82, (len >> 8) & 0xff, len & 0xff]);
}

function derNode(tag, content) {
  return Buffer.concat([Buffer.from([tag]), encodeDerLength(content.length), content]);
}

/**
 * Wraps an SPKI public key DER buffer inside a syntactically valid X.509 PEM
 * certificate so tests exercise real ASN.1 SPKI extraction + WebCrypto RS256.
 */
function wrapSpkiInX509Pem(spkiDer) {
  const version = derNode(0xa0, derNode(0x02, Buffer.from([0x02]))); // v3
  const serial = derNode(0x02, Buffer.from([0x01]));
  const sha256RsaOid = Buffer.from('06092a864886f70d01010b0500', 'hex');
  const sigAlg = derNode(0x30, sha256RsaOid);
  const cnAttr = derNode(0x30, Buffer.concat([
    Buffer.from('0603550403', 'hex'),
    derNode(0x0c, Buffer.from('scholarbird-test')),
  ]));
  const nameSeq = derNode(0x30, derNode(0x31, cnAttr));
  const validity = derNode(0x30, Buffer.concat([
    derNode(0x17, Buffer.from('260101000000Z')),
    derNode(0x17, Buffer.from('300101000000Z')),
  ]));
  const tbs = derNode(0x30, Buffer.concat([
    version,
    serial,
    sigAlg,
    nameSeq,
    validity,
    nameSeq,
    Buffer.from(spkiDer),
  ]));
  const sigBitString = derNode(0x03, Buffer.from([0x00, 0x01, 0x02]));
  const certDer = derNode(0x30, Buffer.concat([tbs, sigAlg, sigBitString]));
  const b64 = certDer.toString('base64').match(/.{1,64}/g).join('\n');
  return `-----BEGIN CERTIFICATE-----\n${b64}\n-----END CERTIFICATE-----`;
}

function b64u(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function createSignedJwt({
  privateKey,
  kid = 'kid-primary',
  alg = 'RS256',
  iss = 'https://securetoken.google.com/scholarbird-6b7f3',
  aud = 'scholarbird-6b7f3',
  sub = 'user_123',
  expOffsetSec = 3600,
  iatOffsetSec = -60,
  nowSec = Math.floor(Date.now() / 1000),
} = {}) {
  const header = { alg, typ: 'JWT', ...(kid ? { kid } : {}) };
  const payload = {
    iss,
    aud,
    sub,
    user_id: sub,
    auth_time: nowSec + iatOffsetSec,
    iat: nowSec + iatOffsetSec,
    exp: nowSec + expOffsetSec,
    email: 'student@scholarbird.app',
  };
  const h = b64u(JSON.stringify(header));
  const p = b64u(JSON.stringify(payload));
  const sig = crypto.sign('RSA-SHA256', Buffer.from(`${h}.${p}`), privateKey);
  return `${h}.${p}.${b64u(sig)}`;
}

const primaryKeyPair = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const altKeyPair = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const primaryPem = wrapSpkiInX509Pem(
  primaryKeyPair.publicKey.export({ type: 'spki', format: 'der' }),
);

function proUserDocResponse(overrides = {}) {
  return new Response(
    JSON.stringify({
      fields: {
        role: { stringValue: 'user' },
        subscriptionStatus: { stringValue: 'premium' },
        subscriptionExpiry: { stringValue: '2028-01-01T00:00:00.000Z' },
        suspended: { booleanValue: false },
        isBanned: { booleanValue: false },
        ...overrides,
      },
    }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
}

const TEST_WORKER_KEY = 'worker-test-fixture-not-a-credential';

function baseEnv(extra = {}) {
  return {
    FIREBASE_PROJECT_ID: 'scholarbird-6b7f3',
    GEMINI_API_KEY: TEST_WORKER_KEY,
    GEMINI_MODEL: 'gemini-3.5-flash-lite',
    GEMINI_FALLBACK_MODELS: 'gemini-3.1-flash-lite,gemini-3.5-flash,gemini-3.8-flash',
    ALLOWED_ORIGINS: 'https://scholarbird-6b7f3.web.app',
    REQUIRE_PRO_ENTITLEMENT: 'true',
    ...extra,
  };
}

function makeRequest({
  method = 'POST',
  origin = 'https://scholarbird-6b7f3.web.app',
  contentType = 'application/json',
  token = null,
  body = { prompt: 'Explain DAAD scholarship.' },
  rawBody = null,
  ip = '203.0.113.10',
} = {}) {
  const headers = new Headers();
  if (origin !== null) headers.set('Origin', origin);
  if (contentType !== null && method === 'POST') headers.set('Content-Type', contentType);
  if (token !== null) headers.set('Authorization', token);
  if (ip) headers.set('CF-Connecting-IP', ip);
  return new Request('https://proxy.example.workers.dev/', {
    method,
    headers,
    body: method === 'POST' ? (rawBody ?? JSON.stringify(body)) : undefined,
  });
}

test('accepts valid Firebase ID token + Pro entitlement and never exposes API key', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });
  let capturedGeminiHeaders = null;
  let capturedGeminiUrl = '';

  const res = await handleProxyRequest(
    makeRequest({ token: `Bearer ${token}` }),
    baseEnv(),
    {
      fetchFn: async (url, init) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), {
            status: 200,
            headers: { 'Cache-Control': 'public, max-age=3600' },
          });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) {
          return proUserDocResponse();
        }
        if (String(url).startsWith(GEMINI_API_BASE)) {
          capturedGeminiUrl = String(url);
          capturedGeminiHeaders = init.headers;
          return new Response(
            JSON.stringify({
              candidates: [{ content: { parts: [{ text: 'DAAD covers tuition.' }] } }],
            }),
            { status: 200 },
          );
        }
        throw new Error(`Unexpected URL ${url}`);
      },
    },
  );

  assert.equal(res.status, 200);
  const json = await res.json();
  assert.equal(json.ok, true);
  assert.equal(json.text, 'DAAD covers tuition.');
  assert.equal(json.model, 'gemini-3.5-flash-lite');
  assert.ok(!capturedGeminiUrl.includes('key='));
  assert.equal(capturedGeminiHeaders['x-goog-api-key'], TEST_WORKER_KEY);
  assert.ok(!JSON.stringify(json).includes(TEST_WORKER_KEY));
});

test('caches Google signing certificates according to Cache-Control max-age', async () => {
  resetWorkerCachesForTesting();
  const now = 1_800_000_000_000;
  const nowSec = Math.floor(now / 1000);
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey, nowSec });
  let certFetchCount = 0;

  const mockFetch = async (url) => {
    if (url === FIREBASE_CERTS_URL) {
      certFetchCount++;
      return new Response(JSON.stringify({ 'kid-primary': primaryPem }), {
        status: 200,
        headers: { 'Cache-Control': 'public, max-age=120' },
      });
    }
    if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: 'ok' }] } }] }));
  };

  await handleProxyRequest(makeRequest({ token: `Bearer ${token}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now,
  });
  await handleProxyRequest(makeRequest({ token: `Bearer ${token}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now + 60_000, // Still within 120s cache window
  });
  assert.equal(certFetchCount, 1);

  await handleProxyRequest(makeRequest({ token: `Bearer ${token}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now + 121_000, // Past 120s max-age -> must refresh certs
  });
  assert.equal(certFetchCount, 2);
});

test('rejects missing auth, invalid signature, wrong audience, expired & future iat tokens', async () => {
  resetWorkerCachesForTesting();
  const now = 1_800_000_000_000;
  const nowSec = Math.floor(now / 1000);

  const mockFetch = async (url) => {
    if (url === FIREBASE_CERTS_URL) {
      return new Response(JSON.stringify({ 'kid-primary': primaryPem }), {
        status: 200,
        headers: { 'Cache-Control': 'public, max-age=3600' },
      });
    }
    throw new Error(`Should not proceed past JWT validation: ${url}`);
  };

  // Missing Authorization
  const rMissing = await handleProxyRequest(makeRequest({ token: null }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now,
  });
  assert.equal(rMissing.status, 401);

  // Invalid signature (signed with alt private key)
  const badSigToken = createSignedJwt({ privateKey: altKeyPair.privateKey, nowSec });
  const rSig = await handleProxyRequest(makeRequest({ token: `Bearer ${badSigToken}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now,
  });
  assert.equal(rSig.status, 401);

  // Wrong audience
  const badAudToken = createSignedJwt({
    privateKey: primaryKeyPair.privateKey,
    aud: 'other-firebase-app',
    nowSec,
  });
  const rAud = await handleProxyRequest(makeRequest({ token: `Bearer ${badAudToken}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now,
  });
  assert.equal(rAud.status, 401);

  // Expired
  const expToken = createSignedJwt({
    privateKey: primaryKeyPair.privateKey,
    expOffsetSec: -10,
    nowSec,
  });
  const rExp = await handleProxyRequest(makeRequest({ token: `Bearer ${expToken}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now,
  });
  assert.equal(rExp.status, 401);

  // Future iat beyond clock skew
  const futureIatToken = createSignedJwt({
    privateKey: primaryKeyPair.privateKey,
    iatOffsetSec: 600,
    nowSec,
  });
  const rIat = await handleProxyRequest(
    makeRequest({ token: `Bearer ${futureIatToken}` }),
    baseEnv(),
    { fetchFn: mockFetch, nowMs: now },
  );
  assert.equal(rIat.status, 401);
});

test('fails closed on free, expired, suspended, missing, or malformed user entitlement docs', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });

  const cases = [
    proUserDocResponse({ subscriptionStatus: { stringValue: 'free' } }),
    proUserDocResponse({ subscriptionExpiry: { stringValue: '2020-01-01T00:00:00.000Z' } }),
    proUserDocResponse({ suspended: { booleanValue: true } }),
    proUserDocResponse({ subscriptionExpiry: { integerValue: 'not-a-timestamp' } }),
    new Response(JSON.stringify({ error: 'Not found' }), { status: 404 }),
    new Response(JSON.stringify({ error: 'Permission denied' }), { status: 403 }),
  ];

  for (const firestoreRes of cases) {
    let geminiCalled = false;
    const res = await handleProxyRequest(
      makeRequest({ token: `Bearer ${token}` }),
      baseEnv(),
      {
        fetchFn: async (url) => {
          if (url === FIREBASE_CERTS_URL) {
            return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
          }
          if (String(url).startsWith(FIRESTORE_REST_BASE)) return firestoreRes;
          geminiCalled = true;
          return new Response('{}', { status: 200 });
        },
      },
    );
    assert.equal(res.status, 403);
    assert.equal(geminiCalled, false);
  }
});

test('enforces strict CORS, payload size limits, unsupported model rejection & rate limits', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });
  const mockFetch = async (url) => {
    if (url === FIREBASE_CERTS_URL) {
      return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
    }
    if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: 'ok' }] } }] }));
  };

  // Disallowed Origin
  const rCors = await handleProxyRequest(
    makeRequest({ origin: 'https://evil.example.com', token: `Bearer ${token}` }),
    baseEnv(),
    { fetchFn: mockFetch },
  );
  assert.equal(rCors.status, 403);

  // Valid preflight
  const rPreflight = await handleProxyRequest(
    makeRequest({ method: 'OPTIONS', origin: 'https://scholarbird-6b7f3.web.app' }),
    baseEnv(),
    { fetchFn: mockFetch },
  );
  assert.equal(rPreflight.status, 204);

  // Oversized body (> 64 KB)
  const rLarge = await handleProxyRequest(
    makeRequest({
      token: `Bearer ${token}`,
      rawBody: JSON.stringify({ prompt: 'A'.repeat(70000) }),
    }),
    baseEnv(),
    { fetchFn: mockFetch },
  );
  assert.equal(rLarge.status, 413);

  // Unsupported model
  const rModel = await handleProxyRequest(
    makeRequest({
      token: `Bearer ${token}`,
      body: { prompt: 'Hello', model: 'gemini-unapproved-model' },
    }),
    baseEnv(),
    { fetchFn: mockFetch },
  );
  assert.equal(rModel.status, 400);

  // Per-isolate rate limit (20 req/min max per user)
  for (let i = 0; i < 20; i++) {
    const ok = await handleProxyRequest(
      makeRequest({ token: `Bearer ${token}`, ip: `198.51.100.${i}` }),
      baseEnv(),
      { fetchFn: mockFetch },
    );
    assert.equal(ok.status, 200);
  }
  const r429 = await handleProxyRequest(
    makeRequest({ token: `Bearer ${token}`, ip: '198.51.100.250' }),
    baseEnv(),
    { fetchFn: mockFetch },
  );
  assert.equal(r429.status, 429);
  assert.ok(Number(r429.headers.get('Retry-After')) >= 1);
});

test('falls back on 404 model availability error ONLY, never on 401/403/429/5xx', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });

  // Case A: 404 on primary -> falls back cleanly to secondary model
  const calledModelsA = [];
  const resA = await handleProxyRequest(
    makeRequest({ token: `Bearer ${token}` }),
    baseEnv(),
    {
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
        calledModelsA.push(String(url));
        if (String(url).includes('gemini-3.5-flash-lite:')) {
          return new Response(
            JSON.stringify({ error: { message: 'models/gemini-3.5-flash-lite is not found' } }),
            { status: 404 },
          );
        }
        return new Response(
          JSON.stringify({ candidates: [{ content: { parts: [{ text: 'fallback ok' }] } }] }),
          { status: 200 },
        );
      },
    },
  );
  assert.equal(resA.status, 200);
  assert.equal(calledModelsA.length, 2);

  // Case B: 429 / 401 must NEVER trigger model fallback
  for (const failStatus of [401, 403, 429, 500]) {
    const calledModelsB = [];
    const resB = await handleProxyRequest(
      makeRequest({ token: `Bearer ${token}` }),
      baseEnv(),
      {
        fetchFn: async (url) => {
          if (url === FIREBASE_CERTS_URL) {
            return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
          }
          if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
          calledModelsB.push(String(url));
          return new Response(
            JSON.stringify({ error: { message: `Simulated ${failStatus}` } }),
            { status: failStatus },
          );
        },
      },
    );
    assert.equal(calledModelsB.length, 1, `Must not fallback on HTTP ${failStatus}`);
    assert.ok(resB.status >= 400);
  }
});

test('relays genuine SSE streaming chunks when stream=true', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });
  const encoder = new TextEncoder();

  const res = await handleProxyRequest(
    makeRequest({
      token: `Bearer ${token}`,
      body: { prompt: 'Stream SOP tips', stream: true },
    }),
    baseEnv(),
    {
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
        assert.ok(String(url).includes('streamGenerateContent?alt=sse'));
        const stream = new ReadableStream({
          start(controller) {
            controller.enqueue(
              encoder.encode(
                'data: {"candidates":[{"content":{"parts":[{"text":"First "}]}}]}\n\n',
              ),
            );
            controller.enqueue(
              encoder.encode(
                'data: {"candidates":[{"content":{"parts":[{"text":"Second."}]}}]}\n\n',
              ),
            );
            controller.close();
          },
        });
        return new Response(stream, { status: 200 });
      },
    },
  );

  assert.equal(res.status, 200);
  assert.ok(res.headers.get('Content-Type').includes('text/event-stream'));
  const text = await res.text();
  assert.ok(text.includes('"First "'));
  assert.ok(text.includes('"Second."'));
  assert.ok(text.includes('data: [DONE]'));
});

test('rejects wrong issuer, unknown kid, missing sub, non-POST methods, and non-JSON Content-Type', async () => {
  resetWorkerCachesForTesting();
  const now = 1_800_000_000_000;
  const nowSec = Math.floor(now / 1000);

  const mockFetch = async (url) => {
    if (url === FIREBASE_CERTS_URL) {
      return new Response(JSON.stringify({ 'kid-primary': primaryPem }), {
        status: 200,
        headers: { 'Cache-Control': 'public, max-age=3600' },
      });
    }
    throw new Error(`Unexpected upstream call: ${url}`);
  };

  // Wrong issuer
  const badIssToken = createSignedJwt({
    privateKey: primaryKeyPair.privateKey,
    iss: 'https://securetoken.google.com/wrong-project',
    nowSec,
  });
  const rIss = await handleProxyRequest(
    makeRequest({ token: `Bearer ${badIssToken}` }),
    baseEnv(),
    { fetchFn: mockFetch, nowMs: now },
  );
  assert.equal(rIss.status, 401);

  // Unknown signing kid
  const unknownKidToken = createSignedJwt({
    privateKey: primaryKeyPair.privateKey,
    kid: 'kid-rotated-unknown',
    nowSec,
  });
  const rKid = await handleProxyRequest(
    makeRequest({ token: `Bearer ${unknownKidToken}` }),
    baseEnv(),
    { fetchFn: mockFetch, nowMs: now },
  );
  assert.equal(rKid.status, 401);

  // Missing subject (sub)
  const missingSubToken = createSignedJwt({
    privateKey: primaryKeyPair.privateKey,
    sub: '',
    nowSec,
  });
  const rSub = await handleProxyRequest(
    makeRequest({ token: `Bearer ${missingSubToken}` }),
    baseEnv(),
    { fetchFn: mockFetch, nowMs: now },
  );
  assert.equal(rSub.status, 401);

  // Disallowed HTTP method (GET -> 405)
  const rMethod = await handleProxyRequest(
    makeRequest({ method: 'GET' }),
    baseEnv(),
    { fetchFn: mockFetch, nowMs: now },
  );
  assert.equal(rMethod.status, 405);

  // Unsupported Content-Type (415)
  const validToken = createSignedJwt({ privateKey: primaryKeyPair.privateKey, nowSec });
  const rContentType = await handleProxyRequest(
    makeRequest({
      contentType: 'text/plain',
      token: `Bearer ${validToken}`,
      rawBody: '{"prompt":"hello"}',
    }),
    baseEnv(),
    { fetchFn: mockFetch, nowMs: now },
  );
  assert.equal(rContentType.status, 415);
});

test('subtracts HTTP Age header when caching signing certificates', async () => {
  resetWorkerCachesForTesting();
  const now = 1_800_000_000_000;
  const nowSec = Math.floor(now / 1000);
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey, nowSec });
  let certFetchCount = 0;

  const mockFetch = async (url) => {
    if (url === FIREBASE_CERTS_URL) {
      certFetchCount++;
      return new Response(JSON.stringify({ 'kid-primary': primaryPem }), {
        status: 200,
        headers: {
          'Cache-Control': 'public, max-age=120',
          Age: '90',
        },
      });
    }
    if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: 'ok' }] } }] }));
  };

  await handleProxyRequest(makeRequest({ token: `Bearer ${token}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now,
  });
  await handleProxyRequest(makeRequest({ token: `Bearer ${token}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now + 20_000, // Remaining TTL = 30s -> cache hit
  });
  assert.equal(certFetchCount, 1);

  await handleProxyRequest(makeRequest({ token: `Bearer ${token}` }), baseEnv(), {
    fetchFn: mockFetch,
    nowMs: now + 31_000, // Past effective 30s TTL -> must re-fetch certs
  });
  assert.equal(certFetchCount, 2);
});

test('allowlists verified Free Tier Gemini 3 models by default and rejects retired/nonexistent models', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });

  const mockFetch = async (url) => {
    if (url === FIREBASE_CERTS_URL) {
      return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
    }
    if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: 'allowed' }] } }] }));
  };

  for (const model of [
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-3.5-flash',
    'gemini-3.8-flash',
  ]) {
    const ok = await handleProxyRequest(
      makeRequest({ token: `Bearer ${token}`, body: { prompt: 'Check model', model } }),
      baseEnv(),
      { fetchFn: mockFetch },
    );
    assert.equal(ok.status, 200);
  }

  for (const blockedModel of ['gemini-2.5-flash', 'gemini-3.8-flash-lite']) {
    const blocked = await handleProxyRequest(
      makeRequest({
        token: `Bearer ${token}`,
        body: { prompt: 'Legacy/unknown model check', model: blockedModel },
      }),
      baseEnv(),
      { fetchFn: mockFetch },
    );
    assert.equal(blocked.status, 400);
  }
});

test('status action enforces auth and returns sanitized configured metadata without secrets', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });

  const unauthRes = await handleProxyRequest(
    makeRequest({ body: { action: 'status' } }),
    baseEnv(),
    { fetchFn: async () => new Response('{}', { status: 200 }) },
  );
  assert.equal(unauthRes.status, 401);

  const okRes = await handleProxyRequest(
    makeRequest({ token: `Bearer ${token}`, body: { action: 'status' } }),
    baseEnv(),
    {
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
        throw new Error('status must not invoke upstream Gemini API');
      },
    },
  );
  assert.equal(okRes.status, 200);
  const json = await okRes.json();
  assert.equal(json.ok, true);
  assert.equal(json.configured, true);
  assert.equal(json.model, 'gemini-3.5-flash-lite');
  assert.ok(!JSON.stringify(json).includes(TEST_WORKER_KEY));
});

test('aborts stalled Gemini upstream fetch via AbortController with sanitized 504 and never falls back', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });
  let geminiAttempts = 0;

  const res = await handleProxyRequest(makeRequest({ token: `Bearer ${token}` }), baseEnv(), {
    upstreamTimeoutMs: 25,
    fetchFn: async (url, init) => {
      if (url === FIREBASE_CERTS_URL) {
        return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
      }
      if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
      geminiAttempts++;
      return new Promise((_, reject) => {
        init.signal.addEventListener('abort', () => {
          const abortErr = new Error('aborted');
          abortErr.name = 'AbortError';
          reject(abortErr);
        });
      });
    },
  });

  assert.equal(res.status, 504);
  assert.equal(geminiAttempts, 1);
  const json = await res.json();
  assert.equal(json.ok, false);
  assert.ok(json.error.includes('timed out'));
  assert.ok(!JSON.stringify(json).includes(TEST_WORKER_KEY));
});

test('clears header timeout on streaming responses so SSE stream completes past upstreamTimeoutMs', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });
  const encoder = new TextEncoder();

  const res = await handleProxyRequest(
    makeRequest({ token: `Bearer ${token}`, body: { prompt: 'Slow stream', stream: true } }),
    baseEnv(),
    {
      upstreamTimeoutMs: 30,
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
        const stream = new ReadableStream({
          async start(controller) {
            controller.enqueue(
              encoder.encode('data: {"candidates":[{"content":{"parts":[{"text":"Chunk 1 "}]}}]}\n\n'),
            );
            // Delay longer than upstreamTimeoutMs (30ms) to confirm connect timer was cleared.
            await new Promise((r) => setTimeout(r, 75));
            controller.enqueue(
              encoder.encode('data: {"candidates":[{"content":{"parts":[{"text":"Chunk 2"}]}}]}\n\n'),
            );
            controller.close();
          },
        });
        return new Response(stream, { status: 200 });
      },
    },
  );

  assert.equal(res.status, 200);
  const sseText = await res.text();
  assert.ok(sseText.includes('"Chunk 1 "'));
  assert.ok(sseText.includes('"Chunk 2"'));
  assert.ok(sseText.includes('data: [DONE]'));
});

test('validateExternalHttpUrl blocks private/loopback/metadata SSRF targets and accepts public URLs', () => {
  assert.equal(validateExternalHttpUrl('http://127.0.0.1:8787/admin'), null);
  assert.equal(validateExternalHttpUrl('http://169.254.169.254/latest/meta-data/'), null);
  assert.equal(validateExternalHttpUrl('http://10.0.0.8/secret'), null);
  assert.equal(validateExternalHttpUrl('http://192.168.1.1/router'), null);
  assert.equal(validateExternalHttpUrl('http://172.16.0.5/internal'), null);
  assert.equal(validateExternalHttpUrl('http://[::1]/'), null);
  assert.equal(validateExternalHttpUrl('http://localhost/test'), null);
  assert.equal(validateExternalHttpUrl('http://metadata.google.internal/computeMetadata/v1/'), null);
  assert.equal(validateExternalHttpUrl('file:///etc/passwd'), null);
  assert.equal(
    validateExternalHttpUrl('si.se/en/apply/scholarships/swedish-institute'),
    'https://si.se/en/apply/scholarships/swedish-institute',
  );
});

test('extractPageImageCandidates prefers hero og:image and filters logos/icons/svgs', () => {
  const html = `
    <html>
      <head>
        <meta content="/assets/site-logo.svg" property="og:image" />
        <meta content="/assets/favicon.png" name="twitter:image" />
        <script type="application/ld+json">
          {"@type":"WebPage","image":"https://cdn.example.edu/photos/kth-campus-aerial.jpg"}
        </script>
      </head>
      <body>
        <img src="/images/small-icon.png" width="32" height="32" alt="icon" />
        <img src="/uploads/university-hall-hero.jpg" width="1200" height="630" alt="Main campus" />
      </body>
    </html>
  `;
  const candidates = extractPageImageCandidates(html, 'https://example.edu/scholarships/2027');
  assert.equal(candidates[0], 'https://cdn.example.edu/photos/kth-campus-aerial.jpg');
  assert.ok(candidates.includes('https://example.edu/uploads/university-hall-hero.jpg'));
  assert.ok(!candidates.some((u) => u.includes('logo') || u.includes('favicon') || u.includes('small-icon')));
});

test('resolveThumbnail enforces auth/entitlement, extracts webpage hero photo, and falls back to Wikimedia', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });

  // 1. SSRF URL is rejected cleanly with 400 and never fetched.
  let ssrfFetchAttempted = false;
  const ssrfRes = await handleProxyRequest(
    makeRequest({
      token: `Bearer ${token}`,
      body: { action: 'resolveThumbnail', url: 'http://169.254.169.254/latest/meta-data/' },
    }),
    baseEnv(),
    {
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
        ssrfFetchAttempted = true;
        return new Response('nope', { status: 500 });
      },
    },
  );
  assert.equal(ssrfRes.status, 400);
  assert.equal(ssrfFetchAttempted, false);

  // 2. Moderator with valid webpage extracts og:image hero photo.
  const moderatorDoc = () =>
    new Response(
      JSON.stringify({
        fields: { role: { stringValue: 'moderator' }, suspended: { booleanValue: false } },
      }),
      { status: 200 },
    );
  const webpageRes = await handleProxyRequest(
    makeRequest({
      token: `Bearer ${token}`,
      body: {
        action: 'resolveThumbnail',
        url: 'https://si.se/en/apply/scholarships/',
        university: 'Swedish Universities',
      },
    }),
    baseEnv(),
    {
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return moderatorDoc();
        return new Response(
          '<html><head><meta property="og:image" content="https://si.se/uploads/stockholm-campus.jpg"></head></html>',
          { status: 200, headers: { 'Content-Type': 'text/html; charset=utf-8' } },
        );
      },
    },
  );
  assert.equal(webpageRes.status, 200);
  const webpageJson = await webpageRes.json();
  assert.equal(webpageJson.ok, true);
  assert.equal(webpageJson.source, 'webpage');
  assert.equal(webpageJson.imageUrl, 'https://si.se/uploads/stockholm-campus.jpg');

  // 3. When target webpage yields no photo, falls back to Wikimedia campus photo.
  const wikiFallbackRes = await handleProxyRequest(
    makeRequest({
      token: `Bearer ${token}`,
      body: {
        action: 'resolveThumbnail',
        url: 'https://si.se/text-only-notice',
        university: 'Uppsala University',
        country: 'Sweden',
      },
    }),
    baseEnv(),
    {
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return moderatorDoc();
        if (String(url).startsWith('https://si.se/')) {
          return new Response('<html><body>No photos here</body></html>', {
            status: 200,
            headers: { 'Content-Type': 'text/html' },
          });
        }
        if (String(url).startsWith('https://en.wikipedia.org/w/api.php')) {
          return new Response(
            JSON.stringify({
              query: {
                pages: {
                  '1': {
                    index: 0,
                    title: 'Uppsala University',
                    thumbnail: {
                      source: 'https://upload.wikimedia.org/wikipedia/commons/uppsala_main.jpg',
                      width: 1200,
                    },
                  },
                },
              },
            }),
            { status: 200 },
          );
        }
        return new Response('', { status: 404 });
      },
    },
  );
  assert.equal(wikiFallbackRes.status, 200);
  const wikiJson = await wikiFallbackRes.json();
  assert.equal(wikiJson.source, 'wikimedia');
  assert.equal(wikiJson.imageUrl, 'https://upload.wikimedia.org/wikipedia/commons/uppsala_main.jpg');
});

test('accepts multimodal flyer payloads larger than 128 KB up to 4 MB limit', async () => {
  resetWorkerCachesForTesting();
  const token = createSignedJwt({ privateKey: primaryKeyPair.privateKey });
  const largeBase64 = 'A'.repeat(220 * 1024); // ~220 KB (> 128 KB old local-proxy cap, < 4 MB limit)

  const res = await handleProxyRequest(
    makeRequest({
      token: `Bearer ${token}`,
      body: {
        prompt: 'Extract fields',
        imageBase64: largeBase64,
        imageMimeType: 'image/jpeg',
      },
    }),
    baseEnv(),
    {
      fetchFn: async (url) => {
        if (url === FIREBASE_CERTS_URL) {
          return new Response(JSON.stringify({ 'kid-primary': primaryPem }), { status: 200 });
        }
        if (String(url).startsWith(FIRESTORE_REST_BASE)) return proUserDocResponse();
        return new Response(
          JSON.stringify({ candidates: [{ content: { parts: [{ text: '{"title":"SI Global"}' }] } }] }),
          { status: 200 },
        );
      },
    },
  );
  assert.equal(res.status, 200);
  const json = await res.json();
  assert.equal(json.ok, true);
});
