import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { handleProxyRequest } from './src/index.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '../../..');

/**
 * Parses a local `.env` file without logging or exposing secret values.
 */
function loadDotEnvMap(filePath) {
  const out = {};
  if (!fs.existsSync(filePath)) return out;
  const content = fs.readFileSync(filePath, 'utf8');
  for (const rawLine of content.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const eqIdx = line.indexOf('=');
    if (eqIdx <= 0) continue;
    const key = line.slice(0, eqIdx).trim();
    let value = line.slice(eqIdx + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    if (key) out[key] = value;
  }
  return out;
}

function buildLocalWorkerEnv() {
  const dotEnv = {
    ...loadDotEnvMap(path.join(repoRoot, '.env')),
    ...loadDotEnvMap(path.join(repoRoot, '.env.local')),
  };
  const getVar = (k, fallback = '') =>
    (process.env[k] !== undefined ? process.env[k] : dotEnv[k]) || fallback;

  return {
    FIREBASE_PROJECT_ID: getVar('FIREBASE_PROJECT_ID', 'scholarbird-6b7f3'),
    GEMINI_API_KEY: getVar('GEMINI_API_KEY') || getVar('GOOGLE_API_KEY'),
    GEMINI_MODEL: getVar('GEMINI_MODEL', 'gemini-3.5-flash-lite'),
    GEMINI_FALLBACK_MODELS: getVar(
      'GEMINI_FALLBACK_MODELS',
      'gemini-3.1-flash-lite,gemini-3.5-flash,gemini-3.8-flash',
    ),
    ALLOWED_ORIGINS: getVar(
      'ALLOWED_ORIGINS',
      'https://scholarbird-6b7f3.web.app,https://scholarbird-6b7f3.firebaseapp.com',
    ),
    ALLOW_LOCALHOST_ORIGINS: 'true',
    REQUIRE_PRO_ENTITLEMENT: getVar('REQUIRE_PRO_ENTITLEMENT', 'true'),
  };
}

function readNodeRequestBody(req, maxBytes = 4 * 1024 * 1024 + 4096) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total <= maxBytes) {
        chunks.push(chunk);
      }
    });
    req.on('end', () => resolve(Buffer.concat(chunks)));
    req.on('error', reject);
  });
}

const host = '127.0.0.1';
const port = Number(process.env.GEMINI_PROXY_PORT || 8787);

const server = http.createServer(async (req, res) => {
  try {
    const workerEnv = buildLocalWorkerEnv();
    const url = `http://${host}:${port}${req.url || '/'}`;
    const headers = new Headers();
    for (const [k, v] of Object.entries(req.headers)) {
      if (Array.isArray(v)) {
        headers.set(k, v.join(', '));
      } else if (typeof v === 'string') {
        headers.set(k, v);
      }
    }

    const method = (req.method || 'GET').toUpperCase();
    const body =
      method === 'GET' || method === 'HEAD' || method === 'OPTIONS'
        ? undefined
        : await readNodeRequestBody(req);

    const webReq = new Request(url, { method, headers, body });
    const webRes = await handleProxyRequest(webReq, workerEnv);

    const outHeaders = {};
    webRes.headers.forEach((value, key) => {
      outHeaders[key] = value;
    });
    res.writeHead(webRes.status, outHeaders);
    if (typeof res.flushHeaders === 'function') {
      res.flushHeaders();
    }

    if (!webRes.body) {
      res.end();
      return;
    }

    const reader = webRes.body.getReader();
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      res.write(Buffer.from(value));
    }
    res.end();
  } catch {
    if (!res.headersSent) {
      res.writeHead(500, { 'Content-Type': 'application/json; charset=utf-8' });
    }
    res.end(JSON.stringify({ ok: false, error: 'Local proxy internal error.' }));
  }
});

server.listen(port, host, () => {
  const env = buildLocalWorkerEnv();
  const configured = Boolean(env.GEMINI_API_KEY && env.GEMINI_API_KEY !== 'YOUR_KEY');
  process.stdout.write(
    `ScholarBird local Gemini proxy listening on http://${host}:${port} (keyConfigured=${configured})\n`,
  );
});
