const test = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');
const path = require('node:path');

function createInMemoryDb() {
  const store = new Map();

  function cloneVal(val) {
    if (val === null || val === undefined || typeof val !== 'object') {
      return val;
    }
    if (val instanceof Date) {
      const copy = new Date(val.getTime());
      copy.toDate = () => new Date(copy.getTime());
      return copy;
    }
    if (Array.isArray(val)) {
      return val.map(cloneVal);
    }
    const out = {};
    for (const [k, v] of Object.entries(val)) {
      out[k] = cloneVal(v);
    }
    return out;
  }

  function applyFieldValue(existing, key, val) {
    if (val && val.__fv === 'delete') {
      delete existing[key];
    } else if (val && val.__fv === 'increment') {
      existing[key] = Number(existing[key] || 0) + val.by;
    } else if (val && val.__fv === 'serverTimestamp') {
      existing[key] = cloneVal(new Date('2026-12-02T12:00:00Z'));
    } else {
      existing[key] = cloneVal(val);
    }
  }

  function applyPatch(target, patch) {
    for (const [k, v] of Object.entries(patch || {})) {
      applyFieldValue(target, k, v);
    }
  }

  function makeDocRef(docPath) {
    const id = docPath.split('/').pop();
    return {
      id,
      path: docPath,
      collection(sub) {
        return makeCollectionRef(`${docPath}/${sub}`);
      },
      async get() {
        const data = store.get(docPath);
        return {
          id,
          exists: data !== undefined,
          data: () => (data === undefined ? undefined : cloneVal(data)),
        };
      },
      async set(data, options = {}) {
        if (options && options.merge && store.has(docPath)) {
          const cur = cloneVal(store.get(docPath));
          applyPatch(cur, data);
          store.set(docPath, cur);
        } else {
          const next = {};
          applyPatch(next, data);
          store.set(docPath, next);
        }
      },
      async update(data) {
        if (!store.has(docPath)) {
          const err = new Error(`Document not found: ${docPath}`);
          err.code = 'not-found';
          throw err;
        }
        const cur = cloneVal(store.get(docPath));
        applyPatch(cur, data);
        store.set(docPath, cur);
      },
      async delete() {
        store.delete(docPath);
      },
    };
  }

  let autoId = 0;
  function makeCollectionRef(colPath, maxDocs = null) {
    return {
      path: colPath,
      limit(n) {
        return makeCollectionRef(colPath, n);
      },
      doc(id) {
        const docId = id || `auto_${++autoId}`;
        return makeDocRef(`${colPath}/${docId}`);
      },
      async get() {
        const prefix = `${colPath}/`;
        const docs = [];
        for (const [k, v] of store.entries()) {
          if (k.startsWith(prefix) && !k.slice(prefix.length).includes('/')) {
            const id = k.slice(prefix.length);
            docs.push({
              id,
              ref: makeDocRef(k),
              exists: true,
              data: () => cloneVal(v),
            });
            if (maxDocs !== null && docs.length >= maxDocs) break;
          }
        }
        return { docs };
      },
      async add(data) {
        const ref = this.doc();
        await ref.set(data);
        return ref;
      },
    };
  }

  return {
    store,
    collection(name) {
      return makeCollectionRef(name);
    },
    async runTransaction(fn) {
      const tx = {
        async get(ref) {
          return ref.get();
        },
        set(ref, data, options) {
          if (options && options.merge && store.has(ref.path)) {
            const cur = cloneVal(store.get(ref.path));
            applyPatch(cur, data);
            store.set(ref.path, cur);
          } else {
            const next = {};
            applyPatch(next, data);
            store.set(ref.path, next);
          }
        },
        update(ref, data) {
          if (!store.has(ref.path)) {
            throw new Error(`Missing doc in tx.update: ${ref.path}`);
          }
          const cur = cloneVal(store.get(ref.path));
          applyPatch(cur, data);
          store.set(ref.path, cur);
        },
      };
      return fn(tx);
    },
  };
}

class MockHttpsError extends Error {
  constructor(code, message, details) {
    super(message);
    this.code = code;
    this.details = details;
  }
}

function loadFunctionsWithMocks() {
  const db = createInMemoryDb();
  const claimsLog = [];
  const revokedUids = [];

  const FieldValue = {
    serverTimestamp: () => ({ __fv: 'serverTimestamp' }),
    increment: (by) => ({ __fv: 'increment', by }),
    delete: () => ({ __fv: 'delete' }),
  };

  const originalLoad = Module._load;
  Module._load = function mockedLoad(request, parent, isMain) {
    if (request === 'firebase-functions/v2/https') {
      return {
        HttpsError: MockHttpsError,
        onCall(arg1, arg2) {
          return typeof arg1 === 'function' ? arg1 : arg2;
        },
        onRequest(arg1, arg2) {
          return typeof arg1 === 'function' ? arg1 : arg2;
        },
      };
    }
    if (request === 'firebase-functions/params') {
      return {
        defineSecret: (name) => ({
          value: () => process.env[name] || '',
        }),
      };
    }
    if (request === 'firebase-admin/app') {
      return { initializeApp: () => ({}) };
    }
    if (request === 'firebase-admin/firestore') {
      return {
        getFirestore: () => db,
        FieldValue,
      };
    }
    if (request === 'firebase-admin/auth') {
      return {
        getAuth: () => ({
          async setCustomUserClaims(uid, claims) {
            claimsLog.push({ uid, claims });
          },
          async revokeRefreshTokens(uid) {
            revokedUids.push(uid);
          },
        }),
      };
    }
    return originalLoad.call(this, request, parent, isMain);
  };

  const targetPath = path.resolve(__dirname, 'index.js');
  delete require.cache[targetPath];
  try {
    const fns = require(targetPath);
    return { fns, db, claimsLog, revokedUids };
  } finally {
    Module._load = originalLoad;
  }
}

test('unauthenticated requests are denied across all security-sensitive callables', async () => {
  const { fns } = loadFunctionsWithMocks();
  for (const name of [
    'startScholarshipTracking',
    'updateScholarshipTracking',
    'moderationApplyAction',
    'verifyApplication',
    'verifyDocument',
    'setUserRole',
    'suspendUser',
    'reinstateUser',
    'bootstrapAdminRole',
    'grantPremiumDemo',
    'createPaymentSession',
    'getPaymentTransactionStatus',
    'processPaymentRefund',
    'verifySslCommerzPayment',
    'confirmAssistancePayment',
    'confirmMentorBookingPayment',
    'submitContentReport',
    'cancelSubscription',
    'aiGenerate',
  ]) {
    await assert.rejects(
      () => fns[name]({ auth: null, data: {} }),
      (err) => err.code === 'unauthenticated',
      `${name} must reject unauthenticated calls`,
    );
  }
});

test('demoted or suspended moderator cannot rely on stale JWT custom claims', async () => {
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('mod1').set({
    role: 'user', // demoted in Firestore
    suspended: false,
  });
  await db.collection('users').doc('mod2').set({
    role: 'moderator',
    suspended: true, // suspended in Firestore
  });
  await db.collection('users').doc('student1').collection('documents').doc('cv').set({
    fileName: 'cv.pdf',
  });

  await assert.rejects(
    () =>
      fns.verifyDocument({
        auth: { uid: 'mod1', token: { role: 'moderator' } },
        data: { userId: 'student1', documentId: 'cv', status: 'verified' },
      }),
    (err) => err.code === 'permission-denied',
  );

  await assert.rejects(
    () =>
      fns.verifyDocument({
        auth: { uid: 'mod2', token: { role: 'moderator' } },
        data: { userId: 'student1', documentId: 'cv', status: 'verified' },
      }),
    (err) => err.code === 'permission-denied',
  );
});

test('assertSafeDocId prevents path traversal in callables', async () => {
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('admin1').set({ role: 'admin', suspended: false });

  await assert.rejects(
    () =>
      fns.verifyDocument({
        auth: { uid: 'admin1', token: { role: 'admin' } },
        data: { userId: 'u1/../admin1', documentId: 'cv', status: 'verified' },
      }),
    (err) => err.code === 'invalid-argument',
  );

  await assert.rejects(
    () =>
      fns.submitContentReport({
        auth: { uid: 'student1', token: {} },
        data: {
          contentType: 'scholarship',
          contentId: '../secrets',
          reason: 'spam',
          description: 'Suspicious content path traversal test.',
        },
      }),
    (err) => err.code === 'invalid-argument',
  );
});

test('bootstrapAdminRole requires verified email and blocks moderators', async () => {
  process.env.ADMIN_EMAILS = 'boss@scholarbird.app';
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('u_unverified').set({ role: 'user' });
  await db.collection('users').doc('u_mod').set({ role: 'moderator' });
  await db.collection('users').doc('u_verified').set({ role: 'user' });

  await assert.rejects(
    () =>
      fns.bootstrapAdminRole({
        auth: {
          uid: 'u_unverified',
          token: { email: 'boss@scholarbird.app', email_verified: false },
        },
        data: {},
      }),
    (err) => err.code === 'failed-precondition',
  );

  await assert.rejects(
    () =>
      fns.bootstrapAdminRole({
        auth: {
          uid: 'u_mod',
          token: { email: 'boss@scholarbird.app', email_verified: true },
        },
        data: {},
      }),
    (err) => err.code === 'failed-precondition',
  );

  const ok = await fns.bootstrapAdminRole({
    auth: {
      uid: 'u_verified',
      token: { email: 'boss@scholarbird.app', email_verified: true },
    },
    data: {},
  });
  assert.equal(ok.role, 'admin');
});

test('setUserRole prevents admin self-demotion and suspendUser blocks self-suspension', async () => {
  const { fns, db, claimsLog, revokedUids } = loadFunctionsWithMocks();
  await db.collection('users').doc('admin1').set({ role: 'admin' });
  await db.collection('users').doc('user2').set({ role: 'user', suspended: false });

  await assert.rejects(
    () =>
      fns.setUserRole({
        auth: { uid: 'admin1', token: { role: 'admin' } },
        data: { userId: 'admin1', targetRole: 'user' },
      }),
    (err) => err.code === 'failed-precondition',
  );

  await assert.rejects(
    () =>
      fns.suspendUser({
        auth: { uid: 'admin1', token: { role: 'admin' } },
        data: { userId: 'admin1' },
      }),
    (err) => err.code === 'failed-precondition',
  );

  const res = await fns.setUserRole({
    auth: { uid: 'admin1', token: { role: 'admin' } },
    data: { userId: 'user2', role: 'moderator' },
  });
  assert.equal(res.role, 'moderator');
  assert.equal(claimsLog.length, 1);
  assert.deepEqual(revokedUids, ['user2']);
});

test('grantPremiumDemo enforces server pricing, atomic receipt, and ALLOW_DEMO_UPGRADES kill-switch', async () => {
  delete process.env.ALLOW_DEMO_UPGRADES;
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('u1').set({ subscriptionStatus: 'free' });

  const out = await fns.grantPremiumDemo({
    auth: { uid: 'u1', token: {} },
    data: { plan: 'pro_six_months', amount: 0, currency: 'USD' }, // forged client price/currency
  });
  assert.equal(out.status, 'PREMIUM');

  const paymentSnap = await db.collection('users').doc('u1').collection('payments').doc(out.transactionId).get();
  assert.equal(paymentSnap.exists, true);
  assert.equal(paymentSnap.data().amount, 4500);
  assert.equal(paymentSnap.data().currency, 'BDT');

  process.env.ALLOW_DEMO_UPGRADES = 'false';
  await assert.rejects(
    () => fns.grantPremiumDemo({ auth: { uid: 'u1', token: {} }, data: { plan: 'pro_yearly' } }),
    (err) => err.code === 'failed-precondition',
  );
  delete process.env.ALLOW_DEMO_UPGRADES;
});

test('verifySslCommerzPayment verifies gateway amount/status and prevents replay', async () => {
  process.env.SSLCOMMERZ_STORE_ID = 'store_test';
  process.env.SSLCOMMERZ_STORE_PASSWORD = 'store_pass_test';
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('u1').set({ subscriptionStatus: 'free' });

  const origFetch = global.fetch;
  try {
    global.fetch = async () => ({
      ok: true,
      async json() {
        return { status: 'VALID', amount: '500.00', currency: 'BDT', tran_id: 'tx_100' };
      },
    });
    await assert.rejects(
      () =>
        fns.verifySslCommerzPayment({
          auth: { uid: 'u1', token: {} },
          data: { plan: 'pro_monthly', valId: 'val_1', tranId: 'tx_100' },
        }),
      (err) => err.code === 'failed-precondition',
    );

    global.fetch = async () => ({
      ok: true,
      async json() {
        return { status: 'VALIDATED', amount: '990.00', currency: 'BDT', tran_id: 'tx_100' };
      },
    });
    const first = await fns.verifySslCommerzPayment({
      auth: { uid: 'u1', token: {} },
      data: { plan: 'pro_monthly', valId: 'val_1', tranId: 'tx_100' },
    });
    assert.equal(first.alreadyProcessed, false);

    const replay = await fns.verifySslCommerzPayment({
      auth: { uid: 'u1', token: {} },
      data: { plan: 'pro_monthly', valId: 'val_1', tranId: 'tx_100' },
    });
    assert.equal(replay.alreadyProcessed, true);
  } finally {
    global.fetch = origFetch;
  }
});

test('aiGenerate enforces Pro entitlement, header auth, mime allowlist, error sanitization & rate limits', async () => {
  process.env.GEMINI_API_KEY = 'AIzaTestSecretShouldNeverLeak12345';
  const { fns, db } = loadFunctionsWithMocks();

  await db.collection('users').doc('freeUser').set({
    role: 'user',
    subscriptionStatus: 'free',
  });
  await db.collection('users').doc('expiredUser').set({
    role: 'user',
    subscriptionStatus: 'premium',
    subscriptionExpiry: new Date(Date.now() - 60000),
  });
  await db.collection('users').doc('proUser').set({
    role: 'user',
    subscriptionStatus: 'premium',
    subscriptionExpiry: new Date(Date.now() + 600000),
  });

  await assert.rejects(
    () => fns.aiGenerate({ auth: { uid: 'freeUser', token: {} }, data: { prompt: 'Hello' } }),
    (err) => err.code === 'permission-denied',
  );
  await assert.rejects(
    () => fns.aiGenerate({ auth: { uid: 'expiredUser', token: {} }, data: { prompt: 'Hello' } }),
    (err) => err.code === 'permission-denied',
  );
  await assert.rejects(
    () =>
      fns.aiGenerate({
        auth: { uid: 'proUser', token: {} },
        data: { prompt: 'Hello', responseMimeType: 'text/html' },
      }),
    (err) => err.code === 'invalid-argument',
  );

  const origFetch = global.fetch;
  let capturedUrl = '';
  let capturedHeaders = {};
  try {
    global.fetch = async (url, init) => {
      capturedUrl = url;
      capturedHeaders = init.headers;
      return {
        ok: true,
        async json() {
          return { candidates: [{ content: { parts: [{ text: 'AI answer' }] } }] };
        },
      };
    };

    const res = await fns.aiGenerate({
      auth: { uid: 'proUser', token: {} },
      data: { prompt: 'Recommend scholarships', responseMimeType: 'application/json' },
    });
    assert.equal(res.ok, true);
    assert.equal(res.text, 'AI answer');
    assert.equal(capturedUrl.includes('?key='), false);
    assert.equal(capturedHeaders['x-goog-api-key'], 'AIzaTestSecretShouldNeverLeak12345');

    // Trigger sliding window exhaustion after 20 total calls in 1 min.
    for (let i = 1; i < 20; i++) {
      await fns.aiGenerate({
        auth: { uid: 'proUser', token: {} },
        data: { prompt: 'Hi' },
      });
    }
    await assert.rejects(
      () => fns.aiGenerate({ auth: { uid: 'proUser', token: {} }, data: { prompt: 'One too many' } }),
      (err) => err.code === 'resource-exhausted',
    );
  } finally {
    global.fetch = origFetch;
  }
});

test('submitContentReport rejects invalid contentType and enforces per-hour rate limit', async () => {
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('reporter').set({ role: 'user', suspended: false });

  await assert.rejects(
    () =>
      fns.submitContentReport({
        auth: { uid: 'reporter', token: {} },
        data: {
          contentType: 'users',
          reason: 'spam',
          description: 'Invalid collection type test.',
        },
      }),
    (err) => err.code === 'invalid-argument',
  );

  for (let i = 0; i < 15; i++) {
    const out = await fns.submitContentReport({
      auth: { uid: 'reporter', token: {} },
      data: {
        contentType: 'scholarship',
        contentId: 'sch_1',
        reason: 'misinformation',
        description: 'Outdated scholarship deadline info here.',
      },
    });
    assert.equal(out.ok, true);
  }

  await assert.rejects(
    () =>
      fns.submitContentReport({
        auth: { uid: 'reporter', token: {} },
        data: {
          contentType: 'scholarship',
          contentId: 'sch_1',
          reason: 'misinformation',
          description: 'Sixteenth report within the hour.',
        },
      }),
    (err) => err.code === 'resource-exhausted',
  );
});

test('assistance request lifecycle & mentor booking payment confirmation enforce server validation', async () => {
  process.env.SSLCOMMERZ_STORE_ID = 'store_test';
  process.env.SSLCOMMERZ_STORE_PASSWORD = 'store_pass_test';
  const { fns, db } = loadFunctionsWithMocks();

  await db.collection('users').doc('studentA').set({
    email: 'studentA@scholarbird.app',
    role: 'user',
    suspended: false,
  });
  await db.collection('users').doc('modA').set({
    role: 'moderator',
    suspended: false,
  });
  await db.collection('mentor_bookings').doc('bk_1').set({
    userId: 'studentA',
    mentorId: 'm_1',
    packageId: 'pkg_1',
    packageName: 'SOP Coaching',
    price: 2000,
    status: 'pending_payment',
  });

  // 1. Create assistance request (server-authoritative price)
  const created = await fns.createAssistanceRequest({
    auth: { uid: 'studentA', token: { email: 'studentA@scholarbird.app' } },
    data: { serviceType: 'sop_review', scholarshipTitle: 'DAAD EPOS' },
  });
  assert.equal(created.amountBdt, 1200);
  assert.equal(created.status, 'pending_payment');

  // Cannot skip straight to completed while pending_payment
  await assert.rejects(
    () =>
      fns.updateAssistanceRequestStatus({
        auth: { uid: 'modA', token: { role: 'moderator' } },
        data: { requestId: created.requestId, status: 'completed' },
      }),
    (err) => err.code === 'failed-precondition',
  );

  // 2. Confirm assistance & mentor payments via mocked SSLCommerz validator
  const origFetch = global.fetch;
  try {
    global.fetch = async (urlStr) => {
      const url = new URL(urlStr);
      const val = url.searchParams.get('val_id');
      return {
        ok: true,
        async json() {
          if (val === 'val_assist') {
            return {
              status: 'VALID',
              amount: '1200.00',
              currency: 'BDT',
              tran_id: 'tr_assist_1',
            };
          }
          return {
            status: 'VALIDATED',
            amount: '2000.00',
            currency: 'BDT',
            tran_id: 'tr_mentor_1',
          };
        },
      };
    };

    const paidAssist = await fns.confirmAssistancePayment({
      auth: { uid: 'studentA', token: {} },
      data: {
        requestId: created.requestId,
        valId: 'val_assist',
        tranId: 'tr_assist_1',
      },
    });
    assert.equal(paidAssist.status, 'paid');

    const completedAssist = await fns.updateAssistanceRequestStatus({
      auth: { uid: 'modA', token: { role: 'moderator' } },
      data: { requestId: created.requestId, status: 'completed' },
    });
    assert.equal(completedAssist.status, 'completed');

    const confirmedBooking = await fns.confirmMentorBookingPayment({
      auth: { uid: 'studentA', token: {} },
      data: { bookingId: 'bk_1', valId: 'val_bk', tranId: 'tr_mentor_1' },
    });
    assert.equal(confirmedBooking.status, 'confirmed');
    assert.equal(confirmedBooking.platformFee, 300);
    assert.equal(confirmedBooking.mentorPayout, 1700);
  } finally {
    global.fetch = origFetch;
  }
});

test('aiGenerate enforces AbortSignal timeout, returns latencyMs, and records AI usage telemetry', async () => {
  const prevKey = process.env.GEMINI_API_KEY;
  process.env.GEMINI_API_KEY = 'test-server-secret';
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('proStudent').set({
    role: 'user',
    subscriptionStatus: 'premium',
    subscriptionExpiry: new Date('2099-01-01T00:00:00Z'),
  });

  const origFetch = global.fetch;
  let capturedSignal = null;
  try {
    global.fetch = async (_url, init) => {
      capturedSignal = init?.signal || null;
      return {
        ok: true,
        async json() {
          return {
            candidates: [{ content: { parts: [{ text: 'ScholarBird AI summary' }] } }],
          };
        },
      };
    };

    const res = await fns.aiGenerate({
      auth: { uid: 'proStudent', token: {} },
      data: { prompt: 'Summarize DAAD scholarship tips.' },
    });

    assert.equal(res.ok, true);
    assert.equal(res.text, 'ScholarBird AI summary');
    assert.equal(typeof res.latencyMs, 'number');
    assert.ok(capturedSignal instanceof AbortSignal, 'Expected AbortSignal.timeout on outbound fetch');

    // Allow non-blocking usage telemetry write to settle.
    await new Promise((r) => setTimeout(r, 25));
    const stats = (
      await db.collection('users').doc('proStudent').collection('aiHub').doc('usageStats').get()
    ).data();
    assert.equal(stats.totalRequests, 1);
    assert.equal(stats.successfulRequests, 1);
    assert.ok(typeof stats.lastLatencyMs === 'number');
  } finally {
    global.fetch = origFetch;
    if (prevKey === undefined) delete process.env.GEMINI_API_KEY;
    else process.env.GEMINI_API_KEY = prevKey;
  }
});

test('private document storage endpoints enforce auth, MIME/size/path validation, ownership & admin review', async () => {
  const prevUrl = process.env.SUPABASE_URL;
  const prevKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  process.env.SUPABASE_URL = 'https://example-project.supabase.co';
  process.env.SUPABASE_SERVICE_ROLE_KEY = 'synthetic-server-service-role-key';

  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('studentA').set({ role: 'user', suspended: false });
  await db.collection('users').doc('studentB').set({ role: 'user', suspended: false });
  await db.collection('users').doc('suspendedUser').set({ role: 'user', suspended: true });
  await db.collection('users').doc('modUser').set({ role: 'moderator', suspended: false });
  await db.collection('users').doc('adminUser').set({ role: 'admin', suspended: false });

  // 1. Unauthenticated caller denied across all 4 endpoints
  for (const fnName of [
    'createDocumentUploadUrl',
    'finalizeDocumentUpload',
    'getDocumentSignedDownloadUrl',
    'deleteUserDocument',
  ]) {
    await assert.rejects(
      () => fns[fnName]({ auth: null, data: { documentType: 'passport' } }),
      (err) => err.code === 'unauthenticated',
    );
  }

  // 2. Suspended user denied upload / download / delete
  await assert.rejects(
    () =>
      fns.createDocumentUploadUrl({
        auth: { uid: 'suspendedUser', token: {} },
        data: {
          documentType: 'passport',
          fileName: 'passport.pdf',
          contentType: 'application/pdf',
          fileSize: 1024,
        },
      }),
    (err) => err.code === 'permission-denied',
  );

  // 3. Invalid MIME, oversized file, and path traversal rejected
  await assert.rejects(
    () =>
      fns.createDocumentUploadUrl({
        auth: { uid: 'studentA', token: {} },
        data: {
          documentType: 'passport',
          fileName: 'malware.exe',
          contentType: 'application/x-msdownload',
          fileSize: 1024,
        },
      }),
    (err) => err.code === 'invalid-argument',
  );
  await assert.rejects(
    () =>
      fns.createDocumentUploadUrl({
        auth: { uid: 'studentA', token: {} },
        data: {
          documentType: 'passport',
          fileName: 'huge.pdf',
          contentType: 'application/pdf',
          fileSize: 11 * 1024 * 1024,
        },
      }),
    (err) => err.code === 'invalid-argument',
  );
  await assert.rejects(
    () =>
      fns.createDocumentUploadUrl({
        auth: { uid: 'studentA', token: {} },
        data: {
          documentType: 'passport',
          fileName: '../other/passport.pdf',
          contentType: 'application/pdf',
          fileSize: 1024,
        },
      }),
    (err) => err.code === 'invalid-argument',
  );

  const origFetch = global.fetch;
  const supabaseCalls = [];
  const uploadedPaths = new Set();
  try {
    global.fetch = async (urlStr, init) => {
      supabaseCalls.push({ url: urlStr, method: init?.method, headers: init?.headers });
      if (urlStr.includes('/storage/v1/object/upload/sign/documents/')) {
        const suffix = urlStr.split('/storage/v1/object/upload/sign/documents/')[1];
        uploadedPaths.add(decodeURIComponent(suffix));
        return {
          ok: true,
          status: 200,
          async json() {
            return {
              url: `/object/upload/sign/documents/${suffix}?token=signed-up-tok`,
              token: 'signed-up-tok',
            };
          },
        };
      }
      if (urlStr.includes('/storage/v1/object/info/documents/')) {
        const suffix = decodeURIComponent(urlStr.split('/storage/v1/object/info/documents/')[1]);
        return { ok: uploadedPaths.has(suffix), status: uploadedPaths.has(suffix) ? 200 : 404, async json() { return {}; } };
      }
      if (urlStr.includes('/storage/v1/object/sign/documents/')) {
        const suffix = urlStr.split('/storage/v1/object/sign/documents/')[1];
        return {
          ok: true,
          status: 200,
          async json() {
            return { signedURL: `/object/sign/documents/${suffix}?token=short-lived-dl` };
          },
        };
      }
      if (init?.method === 'DELETE' && urlStr.includes('/storage/v1/object/documents/')) {
        const suffix = decodeURIComponent(urlStr.split('/storage/v1/object/documents/')[1]);
        uploadedPaths.delete(suffix);
        return { ok: true, status: 200, async json() { return {}; } };
      }
      return { ok: false, status: 404, async json() { return {}; } };
    };

    // 4. Valid owner upload authorization & finalization
    const up = await fns.createDocumentUploadUrl({
      auth: { uid: 'studentA', token: {} },
      data: {
        documentType: 'passport',
        fileName: 'passport scan.pdf',
        contentType: 'application/pdf',
        fileSize: 4096,
      },
    });
    assert.equal(up.ok, true);
    assert.equal(up.bucket, 'documents');
    assert.ok(up.storagePath.startsWith('studentA/passport/'));
    assert.ok(up.signedUploadUrl.startsWith('https://example-project.supabase.co/storage/v1/'));

    // Cross-user path forgery blocked in finalizeDocumentUpload
    await assert.rejects(
      () =>
        fns.finalizeDocumentUpload({
          auth: { uid: 'studentA', token: {} },
          data: {
            documentType: 'passport',
            storagePath: 'studentB/passport/123-passport.pdf',
            fileName: 'passport.pdf',
            contentType: 'application/pdf',
            fileSize: 4096,
          },
        }),
      (err) => err.code === 'permission-denied',
    );

    const committed = await fns.finalizeDocumentUpload({
      auth: { uid: 'studentA', token: {} },
      data: {
        documentType: 'passport',
        storagePath: up.storagePath,
        fileName: up.fileName,
        contentType: up.contentType,
        fileSize: 4096,
      },
    });
    assert.equal(committed.ok, true);
    assert.equal(committed.isPrivateStorage, true);

    const storedDoc = (
      await db.collection('users').doc('studentA').collection('documents').doc('passport').get()
    ).data();
    assert.equal(storedDoc.storagePath, up.storagePath);
    assert.equal(storedDoc.downloadUrl, undefined);

    // 5. Cross-user download denied for studentB; allowed for owner, moderator, and admin
    await assert.rejects(
      () =>
        fns.getDocumentSignedDownloadUrl({
          auth: { uid: 'studentB', token: {} },
          data: { ownerUid: 'studentA', documentType: 'passport' },
        }),
      (err) => err.code === 'permission-denied',
    );

    const ownerDl = await fns.getDocumentSignedDownloadUrl({
      auth: { uid: 'studentA', token: {} },
      data: { documentType: 'passport' },
    });
    assert.equal(ownerDl.expiresInSeconds, 120);
    assert.ok(ownerDl.signedUrl.includes('token=short-lived-dl'));

    const modDl = await fns.getDocumentSignedDownloadUrl({
      auth: { uid: 'modUser', token: {} },
      data: { ownerUid: 'studentA', documentType: 'passport' },
    });
    assert.equal(modDl.ok, true);

    const adminDl = await fns.getDocumentSignedDownloadUrl({
      auth: { uid: 'adminUser', token: {} },
      data: { ownerUid: 'studentA', documentType: 'passport' },
    });
    assert.equal(adminDl.ok, true);

    // 6. Unauthorized delete denied (studentB and moderator); owner delete cleans bucket & metadata
    await assert.rejects(
      () =>
        fns.deleteUserDocument({
          auth: { uid: 'studentB', token: {} },
          data: { ownerUid: 'studentA', documentType: 'passport' },
        }),
      (err) => err.code === 'permission-denied',
    );
    await assert.rejects(
      () =>
        fns.deleteUserDocument({
          auth: { uid: 'modUser', token: {} },
          data: { ownerUid: 'studentA', documentType: 'passport' },
        }),
      (err) => err.code === 'permission-denied',
    );

    const deleted = await fns.deleteUserDocument({
      auth: { uid: 'studentA', token: {} },
      data: { documentType: 'passport' },
    });
    assert.equal(deleted.deleted, true);
    assert.equal(uploadedPaths.has(up.storagePath), false);
    const afterDelete = await db.collection('users').doc('studentA').collection('documents').doc('passport').get();
    assert.equal(afterDelete.exists, false);
  } finally {
    global.fetch = origFetch;
    if (prevUrl === undefined) delete process.env.SUPABASE_URL;
    else process.env.SUPABASE_URL = prevUrl;
    if (prevKey === undefined) delete process.env.SUPABASE_SERVICE_ROLE_KEY;
    else process.env.SUPABASE_SERVICE_ROLE_KEY = prevKey;
  }
});

test('startScholarshipTracking and updateScholarshipTracking reject suspended/banned users and persist valid updates', async () => {
  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('scholarships').doc('sch1').set({
    title: 'Chevening Scholarship',
    university: 'Oxford University',
    country: 'UK',
    degree: 'Masters',
    image: 'https://example.com/sch.png',
    link: 'https://example.com/apply',
    applicationCount: 0,
  });

  const completeProfile = {
    name: 'Active Pro Student',
    email: 'pro@example.com',
    phone: '+8801700000000',
    country: 'Bangladesh',
    nationality: 'Bangladeshi',
    dateOfBirth: '2000-01-01',
    gender: 'Female',
    currentEducation: 'BSc',
    cgpa: '3.9',
    university: 'DU',
    graduationYear: '2024',
    subscriptionStatus: 'premium',
    suspended: false,
    isBanned: false,
  };

  // Free user rejected
  await db.collection('users').doc('freeStudent').set({
    ...completeProfile,
    subscriptionStatus: 'free',
  });
  await assert.rejects(
    () =>
      fns.startScholarshipTracking({
        auth: { uid: 'freeStudent', token: {} },
        data: { scholarshipId: 'sch1' },
      }),
    (err) => err.code === 'permission-denied',
  );

  // Suspended user rejected on startScholarshipTracking
  await db.collection('users').doc('suspendedPro').set({
    ...completeProfile,
    suspended: true,
  });
  await assert.rejects(
    () =>
      fns.startScholarshipTracking({
        auth: { uid: 'suspendedPro', token: {} },
        data: { scholarshipId: 'sch1' },
      }),
    (err) => err.code === 'permission-denied',
  );

  // Active premium user succeeds when profile + required docs exist
  await db.collection('users').doc('activePro').set(completeProfile);
  for (const docType of ['cv', 'sop', 'transcript']) {
    await db
      .collection('users')
      .doc('activePro')
      .collection('documents')
      .doc(docType)
      .set({ fileName: `${docType}.pdf` });
  }
  const started = await fns.startScholarshipTracking({
    auth: { uid: 'activePro', token: {} },
    data: { scholarshipId: 'sch1' },
  });
  assert.equal(started.created, true);
  assert.equal(started.applicationId, 'activePro_sch1');

  // Suspended user cannot call updateScholarshipTracking either
  await db.collection('users').doc('activePro').update({ suspended: true });
  await assert.rejects(
    () =>
      fns.updateScholarshipTracking({
        auth: { uid: 'activePro', token: {} },
        data: { applicationId: 'activePro_sch1', action: 'submitted' },
      }),
    (err) => err.code === 'permission-denied',
  );

  // Reinstated user can update checklist and submit
  await db.collection('users').doc('activePro').update({ suspended: false });
  const updated = await fns.updateScholarshipTracking({
    auth: { uid: 'activePro', token: {} },
    data: {
      applicationId: 'activePro_sch1',
      action: 'checklist',
      checklist: { passport: true, cv: true, sop: true, ignoredField: true },
    },
  });
  assert.equal(updated.ok, true);
  const appSnap = await db.collection('applications').doc('activePro_sch1').get();
  assert.equal(appSnap.data().checklist.passport, true);
  assert.equal(appSnap.data().checklist.ignoredField, undefined);
});

test('verifyApplication and reinstateUser enforce moderator/admin RBAC and emit audit trails', async () => {
  const { fns, db, claimsLog } = loadFunctionsWithMocks();
  await db.collection('users').doc('adminUser').set({ role: 'admin', suspended: false });
  await db.collection('users').doc('modUser').set({ role: 'moderator', suspended: false });
  await db.collection('users').doc('suspendedMod').set({ role: 'moderator', suspended: true });
  await db.collection('users').doc('student1').set({ role: 'user', suspended: true, suspendedReason: 'spam' });

  await db.collection('applications').doc('student1_sch1').set({
    applicationId: 'student1_sch1',
    userId: 'student1',
    scholarshipId: 'sch1',
    scholarshipTitle: 'Erasmus Mundus',
    status: 'pending',
  });
  await db
    .collection('users')
    .doc('student1')
    .collection('applications')
    .doc('student1_sch1')
    .set({
      applicationId: 'student1_sch1',
      userId: 'student1',
      status: 'pending',
    });

  // Suspended moderator blocked from verifyApplication
  await assert.rejects(
    () =>
      fns.verifyApplication({
        auth: { uid: 'suspendedMod', token: { role: 'moderator', suspended: true } },
        data: { applicationId: 'student1_sch1', status: 'accepted' },
      }),
    (err) => err.code === 'permission-denied',
  );

  // Active moderator verifies application, mirrors to user subcollection, and notifies applicant
  const verified = await fns.verifyApplication({
    auth: { uid: 'modUser', token: { role: 'moderator' } },
    data: { applicationId: 'student1_sch1', status: 'accepted', notes: 'Docs look complete' },
  });
  assert.equal(verified.ok, true);
  assert.equal(verified.status, 'accepted');
  const mirroredApp = await db
    .collection('users')
    .doc('student1')
    .collection('applications')
    .doc('student1_sch1')
    .get();
  assert.equal(mirroredApp.data().status, 'accepted');
  const notifDocs = (await db.collection('users').doc('student1').collection('notifications').get()).docs;
  assert.equal(notifDocs.length, 1);

  // Moderators cannot reinstate users; admins can reinstate and clear suspension metadata
  await assert.rejects(
    () =>
      fns.reinstateUser({
        auth: { uid: 'modUser', token: { role: 'moderator' } },
        data: { userId: 'student1' },
      }),
    (err) => err.code === 'permission-denied',
  );
  const reinstated = await fns.reinstateUser({
    auth: { uid: 'adminUser', token: { role: 'admin' } },
    data: { userId: 'student1' },
  });
  assert.equal(reinstated.ok, true);
  assert.equal(reinstated.suspended, false);
  const studentAfter = (await db.collection('users').doc('student1').get()).data();
  assert.equal(studentAfter.suspended, false);
  assert.equal(studentAfter.suspendedReason, undefined);
  assert.ok(claimsLog.some((entry) => entry.uid === 'student1' && entry.claims.suspended === false));
});

function createMockHttpRes() {
  return {
    statusCode: 200,
    contentType: 'application/json',
    body: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    type(ct) {
      this.contentType = ct;
      return this;
    },
    json(payload) {
      this.body = payload;
      return this;
    },
    send(payload) {
      this.body = payload;
      return this;
    },
  };
}

test('SSLCommerz createPaymentSession validates user, active status, pricing tampering, idempotency & sandbox init', async () => {
  const prevId = process.env.SSLCOMMERZ_STORE_ID;
  const prevPw = process.env.SSLCOMMERZ_STORE_PASSWORD;
  const prevSandbox = process.env.SSLCOMMERZ_IS_SANDBOX;
  process.env.SSLCOMMERZ_STORE_ID = 'store_sbx_123';
  process.env.SSLCOMMERZ_STORE_PASSWORD = 'secret_sbx_pw';
  process.env.SSLCOMMERZ_IS_SANDBOX = 'true';

  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('student1').set({
    name: 'Student One',
    email: 's1@scholarbird.app',
    role: 'user',
    suspended: false,
    subscriptionStatus: 'free',
  });
  await db.collection('users').doc('suspended1').set({
    role: 'user',
    suspended: true,
    subscriptionStatus: 'free',
  });
  await db.collection('assistance_requests').doc('ar_1').set({
    id: 'ar_1',
    userId: 'student1',
    serviceType: 'sop_review',
    amountBdt: 1200,
    status: 'pending_payment',
  });
  await db.collection('mentor_packages').doc('pkg_strict').set({
    mentorId: 'mentor_1',
    price: 2500,
    currency: 'BDT',
  });
  await db.collection('mentor_bookings').doc('bk_tampered').set({
    userId: 'student1',
    mentorId: 'mentor_1',
    packageId: 'pkg_strict',
    packageName: 'SOP Audit',
    price: 500, // tampered below canonical mentor_packages price (2500)
    status: 'pending_payment',
  });

  // Invalid user / suspended user denied
  await assert.rejects(
    () =>
      fns.createPaymentSession({
        auth: { uid: 'ghostUser', token: {} },
        data: { category: 'pro_membership', referenceId: 'pro_monthly' },
      }),
    (err) => err.code === 'not-found',
  );
  await assert.rejects(
    () =>
      fns.createPaymentSession({
        auth: { uid: 'suspended1', token: {} },
        data: { category: 'pro_membership', referenceId: 'pro_monthly' },
      }),
    (err) => err.code === 'permission-denied',
  );

  // Client amount manipulation & invalid currency rejected
  await assert.rejects(
    () =>
      fns.createPaymentSession({
        auth: { uid: 'student1', token: {} },
        data: { category: 'pro_membership', referenceId: 'pro_monthly', amount: 1 },
      }),
    (err) => err.code === 'invalid-argument',
  );
  await assert.rejects(
    () =>
      fns.createPaymentSession({
        auth: { uid: 'student1', token: {} },
        data: { category: 'pro_membership', referenceId: 'pro_monthly', currency: 'USD' },
      }),
    (err) => err.code === 'invalid-argument',
  );
  await assert.rejects(
    () =>
      fns.createPaymentSession({
        auth: { uid: 'student1', token: {} },
        data: { category: 'pro_membership', referenceId: '../bad' },
      }),
    (err) => err.code === 'invalid-argument',
  );

  const origFetch = global.fetch;
  let initCalls = 0;
  let lastInitForm = '';
  try {
    global.fetch = async (url, init) => {
      assert.ok(String(url).includes('sandbox.sslcommerz.com/gwprocess/v4/api.php'));
      initCalls++;
      lastInitForm = String(init?.body || '');
      return {
        ok: true,
        async json() {
          return {
            status: 'SUCCESS',
            sessionkey: `sess_${initCalls}`,
            GatewayPageURL: `https://sandbox.sslcommerz.com/EasyCheckOut/sess_${initCalls}`,
          };
        },
      };
    };

    // Valid Pro session + idempotency replay
    const proSess = await fns.createPaymentSession({
      auth: { uid: 'student1', token: {} },
      data: {
        category: 'pro_membership',
        referenceId: 'pro_monthly',
        idempotencyKey: 'idem_pro_1',
      },
    });
    assert.equal(proSess.ok, true);
    assert.equal(proSess.amount, 990);
    assert.equal(proSess.currency, 'BDT');
    assert.equal(proSess.status, 'processing');
    assert.equal(proSess.isSandbox, true);
    assert.ok(proSess.checkoutUrl.includes('sandbox.sslcommerz.com'));
    assert.equal(JSON.stringify(proSess).includes('secret_sbx_pw'), false);

    const replaySess = await fns.createPaymentSession({
      auth: { uid: 'student1', token: {} },
      data: {
        category: 'pro_membership',
        referenceId: 'pro_monthly',
        idempotencyKey: 'idem_pro_1',
      },
    });
    assert.equal(replaySess.replay, true);
    assert.equal(replaySess.transactionId, proSess.transactionId);
    assert.equal(initCalls, 1);

    // Valid Application Assistance session (server price 1200)
    const assistSess = await fns.createPaymentSession({
      auth: { uid: 'student1', token: {} },
      data: { category: 'application_assistance', referenceId: 'ar_1' },
    });
    assert.equal(assistSess.amount, 1200);

    // Mentor booking session enforces canonical mentor_packages price (2500 > tampered 500)
    const mentorSess = await fns.createPaymentSession({
      auth: { uid: 'student1', token: {} },
      data: { category: 'mentor_marketplace', referenceId: 'bk_tampered' },
    });
    assert.equal(mentorSess.amount, 2500);
    assert.ok(lastInitForm.includes('total_amount=2500.00'));
  } finally {
    global.fetch = origFetch;
    if (prevId === undefined) delete process.env.SSLCOMMERZ_STORE_ID;
    else process.env.SSLCOMMERZ_STORE_ID = prevId;
    if (prevPw === undefined) delete process.env.SSLCOMMERZ_STORE_PASSWORD;
    else process.env.SSLCOMMERZ_STORE_PASSWORD = prevPw;
    if (prevSandbox === undefined) delete process.env.SSLCOMMERZ_IS_SANDBOX;
    else process.env.SSLCOMMERZ_IS_SANDBOX = prevSandbox;
  }
});

test('SSLCommerz IPN rejects forged, wrong amount/currency, invalid state transitions, and safely settles & deduplicates across all 3 products + refunds', async () => {
  const prevId = process.env.SSLCOMMERZ_STORE_ID;
  const prevPw = process.env.SSLCOMMERZ_STORE_PASSWORD;
  const prevSandbox = process.env.SSLCOMMERZ_IS_SANDBOX;
  process.env.SSLCOMMERZ_STORE_ID = 'store_sbx_123';
  process.env.SSLCOMMERZ_STORE_PASSWORD = 'secret_sbx_pw';
  process.env.SSLCOMMERZ_IS_SANDBOX = 'true';

  const { fns, db } = loadFunctionsWithMocks();
  const futureExpiry = new Date(Date.now() + 10 * 24 * 60 * 60 * 1000);
  futureExpiry.toDate = () => new Date(futureExpiry.getTime());

  await db.collection('users').doc('admin1').set({ role: 'admin', suspended: false });
  await db.collection('users').doc('studentFree').set({
    role: 'user',
    suspended: false,
    subscriptionStatus: 'free',
  });
  await db.collection('users').doc('studentPro').set({
    role: 'user',
    suspended: false,
    subscriptionStatus: 'premium',
    subscriptionPlan: 'pro_monthly',
    subscriptionExpiry: futureExpiry,
  });
  await db.collection('assistance_requests').doc('ar_ipn').set({
    id: 'ar_ipn',
    userId: 'studentFree',
    serviceType: 'full_review',
    amountBdt: 2500,
    status: 'pending_payment',
  });
  await db.collection('mentor_bookings').doc('bk_ipn').set({
    userId: 'studentFree',
    mentorId: 'mentor_1',
    packageId: 'pkg_coach',
    packageName: 'Full Coaching',
    price: 2000,
    status: 'pending_payment',
  });

  const origFetch = global.fetch;
  let validatorMode = 'valid';
  try {
    global.fetch = async (urlStr) => {
      const url = String(urlStr);
      if (url.includes('/gwprocess/v4/api.php')) {
        return {
          ok: true,
          async json() {
            return {
              status: 'SUCCESS',
              sessionkey: 'sess_ok',
              GatewayPageURL: 'https://sandbox.sslcommerz.com/EasyCheckOut/sess_ok',
            };
          },
        };
      }
      if (url.includes('/validator/api/merchantTransIDvalidationAPI.php')) {
        return {
          ok: true,
          async json() {
            return { status: 'SUCCESS', refund_ref_id: 'REF_GW_001' };
          },
        };
      }
      const parsed = new URL(url);
      const val = parsed.searchParams.get('val_id');
      return {
        ok: true,
        async json() {
          if (validatorMode === 'forged') {
            return { status: 'INVALID_TRANSACTION', tran_id: 'other_tx', amount: '990.00', currency: 'BDT' };
          }
          if (validatorMode === 'wrong_amount') {
            return { status: 'VALID', store_id: 'store_sbx_123', tran_id: parsed.searchParams.get('val_id') === 'val_pro' ? txPro.transactionId : 'x', amount: '10.00', currency: 'BDT' };
          }
          if (validatorMode === 'wrong_currency') {
            return { status: 'VALID', store_id: 'store_sbx_123', tran_id: txPro.transactionId, amount: '990.00', currency: 'USD' };
          }
          if (val === 'val_pro') {
            return { status: 'VALID', store_id: 'store_sbx_123', tran_id: txPro.transactionId, amount: '990.00', currency: 'BDT', bank_tran_id: 'BANK_PRO_1', card_type: 'BKASH-BKash' };
          }
          if (val === 'val_renew') {
            return { status: 'VALID', store_id: 'store_sbx_123', tran_id: txRenew.transactionId, amount: '990.00', currency: 'BDT', bank_tran_id: 'BANK_REN_1' };
          }
          if (val === 'val_assist') {
            return { status: 'VALIDATED', store_id: 'store_sbx_123', tran_id: txAssist.transactionId, amount: '2500.00', currency: 'BDT', bank_tran_id: 'BANK_AR_1' };
          }
          return { status: 'VALID', store_id: 'store_sbx_123', tran_id: txMentor.transactionId, amount: '2000.00', currency: 'BDT', bank_tran_id: 'BANK_BK_1' };
        },
      };
    };

    var txPro = await fns.createPaymentSession({
      auth: { uid: 'studentFree', token: {} },
      data: { category: 'pro_membership', referenceId: 'pro_monthly' },
    });
    var txFail = await fns.createPaymentSession({
      auth: { uid: 'studentFree', token: {} },
      data: { category: 'pro_membership', referenceId: 'pro_monthly' },
    });
    var txCancel = await fns.createPaymentSession({
      auth: { uid: 'studentFree', token: {} },
      data: { category: 'pro_membership', referenceId: 'pro_monthly' },
    });
    var txRenew = await fns.createPaymentSession({
      auth: { uid: 'studentPro', token: {} },
      data: { category: 'pro_membership', referenceId: 'pro_monthly' },
    });
    var txAssist = await fns.createPaymentSession({
      auth: { uid: 'studentFree', token: {} },
      data: { category: 'application_assistance', referenceId: 'ar_ipn' },
    });
    var txMentor = await fns.createPaymentSession({
      auth: { uid: 'studentFree', token: {} },
      data: { category: 'mentor_marketplace', referenceId: 'bk_ipn' },
    });

    // Browser redirect callback MUST NOT activate Pro
    const cbRes = createMockHttpRes();
    await fns.sslcommerzCallback({ method: 'GET', query: { mode: 'success', tran_id: txPro.transactionId }, body: {} }, cbRes);
    assert.equal(cbRes.statusCode, 200);
    assert.equal(cbRes.contentType, 'html');
    assert.equal((await db.collection('users').doc('studentFree').get()).data().subscriptionStatus, 'free');

    // Unknown tran_id on IPN returns 404; mismatched store_id returns 403
    const missingRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: 'unknown_tx', status: 'VALID', val_id: 'v1', store_id: 'store_sbx_123' } }, missingRes);
    assert.equal(missingRes.statusCode, 404);

    const forgedMerchantRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txPro.transactionId, status: 'VALID', val_id: 'val_pro', store_id: 'evil_store' } }, forgedMerchantRes);
    assert.equal(forgedMerchantRes.statusCode, 403);

    // Forged validator / wrong amount / wrong currency rejected without activating Pro
    validatorMode = 'forged';
    const forgedValRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txPro.transactionId, status: 'VALID', val_id: 'val_pro', store_id: 'store_sbx_123' } }, forgedValRes);
    assert.equal(forgedValRes.statusCode, 400);

    validatorMode = 'wrong_amount';
    const wrongAmtRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txPro.transactionId, status: 'VALID', val_id: 'val_pro', store_id: 'store_sbx_123' } }, wrongAmtRes);
    assert.equal(wrongAmtRes.statusCode, 400);

    validatorMode = 'wrong_currency';
    const wrongCurRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txPro.transactionId, status: 'VALID', val_id: 'val_pro', store_id: 'store_sbx_123' } }, wrongCurRes);
    assert.equal(wrongCurRes.statusCode, 400);
    assert.equal((await db.collection('users').doc('studentFree').get()).data().subscriptionStatus, 'free');

    // Failed and Cancelled IPNs transition cleanly without granting entitlements and block late 'paid' transition
    const failRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txFail.transactionId, status: 'FAILED', store_id: 'store_sbx_123' } }, failRes);
    assert.equal(failRes.statusCode, 200);
    assert.equal(failRes.body.status, 'failed');

    const cancelRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txCancel.transactionId, status: 'CANCELLED', store_id: 'store_sbx_123' } }, cancelRes);
    assert.equal(cancelRes.statusCode, 200);
    assert.equal(cancelRes.body.status, 'cancelled');

    validatorMode = 'valid';
    const failToPaidRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txFail.transactionId, status: 'VALID', val_id: 'val_pro', store_id: 'store_sbx_123' } }, failToPaidRes);
    assert.ok(failToPaidRes.statusCode >= 400);

    // Valid IPNs activate Free->Pro, Pro renewal extension, Assistance, and Mentor booking (15% fee / 85% payout)
    const okProRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txPro.transactionId, status: 'VALID', val_id: 'val_pro', store_id: 'store_sbx_123' } }, okProRes);
    assert.equal(okProRes.statusCode, 200);
    assert.equal(okProRes.body.status, 'paid');
    assert.equal((await db.collection('users').doc('studentFree').get()).data().subscriptionStatus, 'premium');

    // Duplicate IPN is strictly idempotent
    const dupProRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txPro.transactionId, status: 'VALID', val_id: 'val_pro', store_id: 'store_sbx_123' } }, dupProRes);
    assert.equal(dupProRes.statusCode, 200);
    assert.equal(dupProRes.body.alreadyProcessed, true);

    // Pro renewal extends beyond existing futureExpiry (+30 days -> ~40 days out)
    const okRenewRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txRenew.transactionId, status: 'VALID', val_id: 'val_renew', store_id: 'store_sbx_123' } }, okRenewRes);
    assert.equal(okRenewRes.statusCode, 200);
    const renewedExpiry = (await db.collection('users').doc('studentPro').get()).data().subscriptionExpiry;
    assert.ok(renewedExpiry.getTime() > futureExpiry.getTime() + 25 * 24 * 60 * 60 * 1000);

    // Assistance & Mentor IPN activation
    const okAssistRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txAssist.transactionId, status: 'VALID', val_id: 'val_assist', store_id: 'store_sbx_123' } }, okAssistRes);
    assert.equal(okAssistRes.statusCode, 200);
    assert.equal((await db.collection('assistance_requests').doc('ar_ipn').get()).data().status, 'paid');

    const okMentorRes = createMockHttpRes();
    await fns.sslcommerzIpn({ method: 'POST', body: { tran_id: txMentor.transactionId, status: 'VALID', val_id: 'val_mentor', store_id: 'store_sbx_123' } }, okMentorRes);
    assert.equal(okMentorRes.statusCode, 200);
    const bookingAfter = (await db.collection('mentor_bookings').doc('bk_ipn').get()).data();
    assert.equal(bookingAfter.status, 'confirmed');
    assert.equal(bookingAfter.platformFee, 300);
    assert.equal(bookingAfter.mentorPayout, 1700);

    // Owner checks trusted status via getPaymentTransactionStatus
    const statusCheck = await fns.getPaymentTransactionStatus({
      auth: { uid: 'studentFree', token: {} },
      data: { transactionId: txPro.transactionId },
    });
    assert.equal(statusCheck.status, 'paid');
    await assert.rejects(
      () =>
        fns.getPaymentTransactionStatus({
          auth: { uid: 'studentPro', token: {} },
          data: { transactionId: txPro.transactionId },
        }),
      (err) => err.code === 'permission-denied',
    );

    // Refunds: student denied; admin refunds Pro, Assistance, and Mentor booking & revokes entitlements
    await assert.rejects(
      () =>
        fns.processPaymentRefund({
          auth: { uid: 'studentFree', token: {} },
          data: { transactionId: txPro.transactionId },
        }),
      (err) => err.code === 'permission-denied',
    );
    const refundedPro = await fns.processPaymentRefund({
      auth: { uid: 'admin1', token: { role: 'admin' } },
      data: { transactionId: txPro.transactionId, reason: 'Duplicate order refund' },
    });
    assert.equal(refundedPro.status, 'refunded');
    assert.equal((await db.collection('users').doc('studentFree').get()).data().subscriptionStatus, 'free');

    await fns.processPaymentRefund({
      auth: { uid: 'admin1', token: { role: 'admin' } },
      data: { transactionId: txAssist.transactionId },
    });
    assert.equal((await db.collection('assistance_requests').doc('ar_ipn').get()).data().status, 'refunded');

    await fns.processPaymentRefund({
      auth: { uid: 'admin1', token: { role: 'admin' } },
      data: { transactionId: txMentor.transactionId },
    });
    assert.equal((await db.collection('mentor_bookings').doc('bk_ipn').get()).data().status, 'refunded');
  } finally {
    global.fetch = origFetch;
    if (prevId === undefined) delete process.env.SSLCOMMERZ_STORE_ID;
    else process.env.SSLCOMMERZ_STORE_ID = prevId;
    if (prevPw === undefined) delete process.env.SSLCOMMERZ_STORE_PASSWORD;
    else process.env.SSLCOMMERZ_STORE_PASSWORD = prevPw;
    if (prevSandbox === undefined) delete process.env.SSLCOMMERZ_IS_SANDBOX;
    else process.env.SSLCOMMERZ_IS_SANDBOX = prevSandbox;
  }
});

test('SSLCommerz concurrency guards, strict tran_id check, suspended mod status lockout & USD package currency work accurately', async () => {
  const prevId = process.env.SSLCOMMERZ_STORE_ID;
  const prevPw = process.env.SSLCOMMERZ_STORE_PASSWORD;
  process.env.SSLCOMMERZ_STORE_ID = 'store_sbx_123';
  process.env.SSLCOMMERZ_STORE_PASSWORD = 'secret_sbx_pw';

  const { fns, db } = loadFunctionsWithMocks();
  await db.collection('users').doc('student1').set({ role: 'user', suspended: false, subscriptionStatus: 'free' });
  await db.collection('users').doc('modSusp').set({ role: 'moderator', suspended: true });
  await db.collection('mentor_packages').doc('pkg_usd').set({ mentorId: 'm_usd', price: 50, currency: 'USD' });
  await db.collection('mentor_bookings').doc('bk_usd').set({
    userId: 'student1',
    mentorId: 'm_usd',
    packageId: 'pkg_usd',
    packageName: 'Global Review',
    price: 50,
    currency: 'USD',
    status: 'pending_payment',
  });

  // 1. In-flight pending idempotency key rejects parallel initiation (`aborted`);
  //    completed `paid` idempotency key rejects re-initiation (`failed-precondition`).
  await db.collection('payment_transactions').doc('tx_inflight').set({
    transactionId: 'tx_inflight',
    uid: 'student1',
    status: 'pending',
  });
  await db.collection('users').doc('student1').collection('paymentIdempotency').doc('idem_inflight').set({
    transactionId: 'tx_inflight',
  });
  await assert.rejects(
    () =>
      fns.createPaymentSession({
        auth: { uid: 'student1', token: {} },
        data: { category: 'pro_membership', referenceId: 'pro_monthly', idempotencyKey: 'idem_inflight' },
      }),
    (err) => err.code === 'aborted',
  );

  await db.collection('payment_transactions').doc('tx_done').set({
    transactionId: 'tx_done',
    uid: 'student1',
    status: 'paid',
  });
  await db.collection('users').doc('student1').collection('paymentIdempotency').doc('idem_done').set({
    transactionId: 'tx_done',
  });
  await assert.rejects(
    () =>
      fns.createPaymentSession({
        auth: { uid: 'student1', token: {} },
        data: { category: 'pro_membership', referenceId: 'pro_monthly', idempotencyKey: 'idem_done' },
      }),
    (err) => err.code === 'failed-precondition',
  );

  // 2. Suspended moderator cannot inspect another user's payment transaction
  await assert.rejects(
    () =>
      fns.getPaymentTransactionStatus({
        auth: { uid: 'modSusp', token: { role: 'moderator', suspended: true } },
        data: { transactionId: 'tx_done' },
      }),
    (err) => err.code === 'permission-denied',
  );

  const origFetch = global.fetch;
  try {
    // 3. Mismatched BDT currency rejected for USD mentor package; matching USD accepted & fast IPN race keeps `paid`
    await assert.rejects(
      () =>
        fns.createPaymentSession({
          auth: { uid: 'student1', token: {} },
          data: { category: 'mentor_marketplace', referenceId: 'bk_usd', currency: 'BDT' },
        }),
      (err) => err.code === 'invalid-argument',
    );

    global.fetch = async (url, init) => {
      if (String(url).includes('/gwprocess/v4/api.php')) {
        const params = new URLSearchParams(String(init?.body || ''));
        const generatedTranId = params.get('tran_id');
        assert.equal(params.get('currency'), 'USD');
        // Simulate ultra-fast IPN settling `pending -> paid` before gwprocess caller updates `processing`
        await db.collection('payment_transactions').doc(generatedTranId).update({ status: 'paid' });
        return {
          ok: true,
          async json() {
            return {
              status: 'SUCCESS',
              sessionkey: 'sess_fast',
              GatewayPageURL: 'https://sandbox.sslcommerz.com/EasyCheckOut/sess_fast',
            };
          },
        };
      }
      // Missing tran_id from validator must fail (`permission-denied` mapped to HTTP 403)
      return {
        ok: true,
        async json() {
          return { status: 'VALID', amount: '50.00', currency: 'USD', store_id: 'store_sbx_123' };
        },
      };
    };

    const fastRes = await fns.createPaymentSession({
      auth: { uid: 'student1', token: {} },
      data: { category: 'mentor_marketplace', referenceId: 'bk_usd', currency: 'USD' },
    });
    assert.equal(fastRes.currency, 'USD');
    // Must stay `paid` and NOT regress to `processing`
    assert.equal(
      (await db.collection('payment_transactions').doc(fastRes.transactionId).get()).data().status,
      'paid',
    );

    // Validator omitting `tran_id` rejected on IPN
    await db.collection('payment_transactions').doc('tx_missing_gw_id').set({
      transactionId: 'tx_missing_gw_id',
      uid: 'student1',
      category: 'mentor_marketplace',
      referenceId: 'bk_usd',
      amount: 50,
      currency: 'USD',
      status: 'processing',
    });
    const badValRes = createMockHttpRes();
    await fns.sslcommerzIpn(
      { method: 'POST', body: { tran_id: 'tx_missing_gw_id', status: 'VALID', val_id: 'v_no_tran', store_id: 'store_sbx_123', currency: 'USD' } },
      badValRes,
    );
    assert.equal(badValRes.statusCode, 403);
  } finally {
    global.fetch = origFetch;
    if (prevId === undefined) delete process.env.SSLCOMMERZ_STORE_ID;
    else process.env.SSLCOMMERZ_STORE_ID = prevId;
    if (prevPw === undefined) delete process.env.SSLCOMMERZ_STORE_PASSWORD;
    else process.env.SSLCOMMERZ_STORE_PASSWORD = prevPw;
  }
});
