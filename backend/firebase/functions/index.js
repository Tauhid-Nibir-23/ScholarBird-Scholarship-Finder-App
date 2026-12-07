const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const crypto = require('node:crypto');

const GEMINI_API_KEY = defineSecret('GEMINI_API_KEY');
const SSLCOMMERZ_STORE_ID = defineSecret('SSLCOMMERZ_STORE_ID');
const SSLCOMMERZ_STORE_PASSWORD = defineSecret('SSLCOMMERZ_STORE_PASSWORD');
const SUPABASE_URL_SECRET = defineSecret('SUPABASE_URL');
const SUPABASE_SERVICE_ROLE_KEY = defineSecret('SUPABASE_SERVICE_ROLE_KEY');

initializeApp();
const db = getFirestore();

const DOC_ID_PATTERN = /^[A-Za-z0-9._-]{1,128}$/;

function assertSafeDocId(raw, fieldName = 'id') {
  const id = String(raw || '').trim();
  if (!id || id === '.' || id === '..' || !DOC_ID_PATTERN.test(id)) {
    throw new HttpsError('invalid-argument', `Invalid ${fieldName}.`);
  }
  return id;
}

function sanitizeErrorMessage(raw) {
  return String(raw || 'Internal error')
    .replace(/([?&]key=)[^&\s]+/gi, '$1[REDACTED]')
    .replace(/([?&]token=)[^&\s]+/gi, '$1[REDACTED]')
    .replace(/(Bearer\s+)[A-Za-z0-9\-._~+/]+=*/gi, '$1[REDACTED]')
    .replace(/\beyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/g, '[REDACTED_JWT]')
    .replace(/AIza[0-9A-Za-z\-_]{10,}/g, '[REDACTED]')
    .slice(0, 300);
}

async function syncAuthClaimsBestEffort(uid, claims, { revokeTokens = false } = {}) {
  try {
    const auth = getAuth();
    await auth.setCustomUserClaims(uid, claims);
    if (revokeTokens) {
      await auth.revokeRefreshTokens(uid);
    }
  } catch (err) {
    console.warn('syncAuthClaimsBestEffort skipped:', sanitizeErrorMessage(err?.message || err));
  }
}

const REQUIRED_FIELDS = {
  'Full Name': ['name', 'displayName'],
  Email: ['email'],
  Phone: ['phone'],
  Country: ['country'],
  Nationality: ['nationality'],
  'Date of Birth': ['dateOfBirth'],
  Gender: ['gender'],
  'Current Education': ['currentEducation', 'education', 'degree'],
  CGPA: ['cgpa'],
  'University/College': ['university'],
  'Graduation Year': ['graduationYear'],
};

const text = (data, keys) => keys.map((key) => data[key]).find(
  (value) => value !== null && value !== undefined && String(value).trim() && String(value) !== '0',
);

exports.startScholarshipTracking = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Please login first.');
  const scholarshipId = assertSafeDocId(request.data?.scholarshipId, 'scholarshipId');

  const uid = request.auth.uid;
  const userRef = db.collection('users').doc(uid);
  const scholarshipRef = db.collection('scholarships').doc(scholarshipId);
  const [userSnapshot, scholarshipSnapshot, documentsSnapshot] = await Promise.all([
    userRef.get(), scholarshipRef.get(), userRef.collection('documents').get(),
  ]);
  if (!scholarshipSnapshot.exists) throw new HttpsError('not-found', 'Scholarship not found.');
  const profile = userSnapshot.data() || {};
  if (
    profile.suspended === true ||
    profile.isBanned === true ||
    request.auth.token?.suspended === true
  ) {
    throw new HttpsError('permission-denied', 'Account is suspended or banned.');
  }
  const expiry = profile.subscriptionExpiry?.toDate?.();
  if (String(profile.subscriptionStatus || '').toLowerCase() !== 'premium' || (expiry && expiry <= new Date())) {
    throw new HttpsError('permission-denied', 'Premium subscription is required to apply.');
  }
  const documents = Object.fromEntries(documentsSnapshot.docs.map((doc) => [doc.id, doc.data()]));
  const missing = Object.entries(REQUIRED_FIELDS)
    .filter(([, keys]) => !text(profile, keys))
    .map(([label]) => label);
  for (const [id, label] of [['cv', 'CV'], ['sop', 'SOP'], ['transcript', 'Transcript']]) {
    if (!text(documents[id] || {}, ['fileName', 'downloadUrl'])) missing.push(label);
  }
  if (missing.length) throw new HttpsError('failed-precondition', 'Profile is incomplete.', { missing });

  const applicationId = `${uid}_${scholarshipId}`;
  const applicationRef = db.collection('applications').doc(applicationId);
  const userApplicationRef = userRef.collection('applications').doc(applicationId);
  const scholarship = scholarshipSnapshot.data() || {};
  const outcome = await db.runTransaction(async (transaction) => {
    if ((await transaction.get(applicationRef)).exists) return { created: false };
    const checklist = Object.fromEntries(['passport', 'cv', 'sop', 'recommendationLetter', 'transcript', 'ielts', 'researchProposal'].map((id) => [id, false]));
    const record = {
      applicationId, userId: uid, scholarshipId,
      scholarshipTitle: String(scholarship.title || ''), university: String(scholarship.university || ''),
      country: String(scholarship.country || ''), deadline: scholarship.deadline || null,
      status: 'IN_PROGRESS', currentStep: 0, progress: 0, checklist,
      appliedDate: FieldValue.serverTimestamp(), lastUpdated: FieldValue.serverTimestamp(),
      notes: '', adminNotes: '', reviewedBy: null, reviewedAt: null,
      profileSnapshot: profile, documentsSnapshot: documents,
      title: String(scholarship.title || ''), degree: String(scholarship.degree || ''), image: String(scholarship.image || ''),
    };
    transaction.set(applicationRef, record);
    transaction.set(userApplicationRef, record);
    transaction.update(scholarshipRef, { applicationCount: FieldValue.increment(1) });
    return { created: true };
  });
  return { applicationId, ...outcome, officialUrl: String(scholarship.link || '') };
});


exports.updateScholarshipTracking = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Please login first.');
  const applicationId = assertSafeDocId(request.data?.applicationId, 'applicationId');
  const action = String(request.data?.action || '').trim();
  if (!['submitted', 'checklist'].includes(action)) {
    throw new HttpsError('invalid-argument', 'Invalid tracking update.');
  }
  const uid = request.auth.uid;
  const applicationRef = db.collection('applications').doc(applicationId);
  const userRef = db.collection('users').doc(uid).collection('applications').doc(applicationId);
  const updates = { lastUpdated: FieldValue.serverTimestamp() };
  if (action === 'submitted') {
    Object.assign(updates, { status: 'SUBMITTED', currentStep: 2, progress: 30, submittedAt: FieldValue.serverTimestamp() });
  } else {
    const checklist = request.data?.checklist;
    if (!checklist || typeof checklist !== 'object') throw new HttpsError('invalid-argument', 'Checklist is required.');
    const allowed = new Set(['passport', 'cv', 'sop', 'recommendationLetter', 'transcript', 'ielts', 'researchProposal']);
    const clean = Object.fromEntries(Object.entries(checklist).filter(([key]) => allowed.has(key)).map(([key, value]) => [key, value === true]));
    const complete = Object.values(clean).filter(Boolean).length;
    Object.assign(updates, { checklist: clean, progress: Math.min(25, Math.round((complete / 7) * 25)), currentStep: complete === 7 ? 1 : 0 });
  }
  await db.runTransaction(async (transaction) => {
    const [snapshot, userSnap] = await Promise.all([
      transaction.get(applicationRef),
      transaction.get(db.collection('users').doc(uid)),
    ]);
    const userData = userSnap.exists ? (userSnap.data() || {}) : {};
    if (
      userData.suspended === true ||
      userData.isBanned === true ||
      request.auth.token?.suspended === true
    ) {
      throw new HttpsError('permission-denied', 'Account is suspended or banned.');
    }
    if (!snapshot.exists || snapshot.data().userId !== uid) throw new HttpsError('not-found', 'Application not found.');
    transaction.update(applicationRef, updates);
    transaction.update(userRef, updates);
  });
  return { ok: true };
});

// =============================================================================
// Moderation endpoints (v2 onCall). All three funnel writes through Firestore
// transactions so the audit-log entry is written atomically with the report
// update. They enforce moderator-only access via the caller's custom claim
// (`moderator` / `admin` / `superadmin`) — same model as the rest of the app.
// =============================================================================

const MOD_STATUSES = new Set([
  'open',
  'inReview',
  'awaitingAdmin',
  'resolved',
  'dismissed',
]);
const MOD_RESOLUTIONS = new Set([
  'noAction',
  'contentHidden',
  'contentRemoved',
  'userWarned',
  'userSuspended',
  'referredToAdmin',
]);
const MOD_PRIORITIES = new Set(['low', 'medium', 'high', 'urgent']);
const RESOLUTION_HIDES = new Set(['contentHidden', 'contentRemoved']);
const RESOLUTION_REMOVES = new Set(['contentRemoved']);
const RESOLUTION_WARNED = new Set(['userWarned', 'userSuspended']);

async function assertModerator(request) {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Please login first.');
  }
  const uid = request.auth.uid;
  const token = request.auth.token || {};
  // Always read the live users/{uid} document so role demotions, suspensions,
  // or bans take effect immediately without waiting for cached JWT expiry.
  const snap = await db.collection('users').doc(uid).get();
  const data = snap.exists ? (snap.data() || {}) : {};
  const role = String(data.role || token.role || '').trim();
  const suspended = data.suspended === true || token.suspended === true;
  const banned = data.isBanned === true;

  if (!['moderator', 'admin'].includes(role)) {
    throw new HttpsError(
      'permission-denied',
      'Moderator access is required for this action.',
    );
  }
  if (suspended || banned) {
    throw new HttpsError(
      'permission-denied',
      'Your moderator account is currently suspended.',
    );
  }
  return { uid, role };
}

async function assertAdmin(request) {
  const { uid, role } = await assertModerator(request);
  if (role !== 'admin') {
    throw new HttpsError(
      'permission-denied',
      'Admin access is required for this action.',
    );
  }
  return { uid, role };
}

async function writeActivityLog(entry) {
  const ref = db.collection('activity_logs').doc();
  await ref.set({
    id: ref.id,
    createdAt: FieldValue.serverTimestamp(),
    ...entry,
  });
  return ref.id;
}

async function applyContentSideEffects(report, resolution) {
  if (!RESOLUTION_HIDES.has(resolution)) return;
  const id = report.contentId;
  if (!id) return;
  const type = report.contentType;
  const collection = (() => {
    switch (type) {
      case 'scholarship':
        return 'scholarships';
      case 'mentor':
        return 'mentors_marketplace';
      case 'mentorPackage':
        return 'mentor_packages';
      case 'mentorReview':
        return 'mentor_reviews';
      case 'reference':
        return 'reference_points';
      default:
        return null;
    }
  })();
  if (!collection) return;
  const ref = db.collection(collection).doc(id);
  const snap = await ref.get();
  if (!snap.exists) return;
  const update = {
    isHidden: true,
    isFlagged: true,
    hiddenAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
  if (RESOLUTION_REMOVES.has(resolution)) {
    update.isRemoved = true;
  }
  await ref.update(update);
}

exports.moderationApplyAction = onCall(async (request) => {
  const { uid } = await assertModerator(request);
  const reportId = assertSafeDocId(request.data?.reportId, 'reportId');
  const targetStatus = String(request.data?.targetStatus || '').trim();
  if (!MOD_STATUSES.has(targetStatus)) {
    throw new HttpsError('invalid-argument', `Unknown status "${targetStatus}".`);
  }
  const resolution = request.data?.resolution == null
    ? null
    : String(request.data.resolution);
  if (resolution !== null && !MOD_RESOLUTIONS.has(resolution)) {
    throw new HttpsError(
      'invalid-argument',
      `Unknown resolution "${resolution}".`,
    );
  }
  const priority = request.data?.priority == null
    ? null
    : String(request.data.priority);
  if (priority !== null && !MOD_PRIORITIES.has(priority)) {
    throw new HttpsError('invalid-argument', `Unknown priority "${priority}".`);
  }
  const notes = String(request.data?.notes || '').slice(0, 2000);
  const assignToSelf = request.data?.assignToSelf === true;

  const reportRef = db.collection('content_reports').doc(reportId);
  const result = await db.runTransaction(async (tx) => {
    const snap = await tx.get(reportRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Report not found.');
    }
    const before = snap.data();
    const updates = {
      status: targetStatus,
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (priority !== null) updates.priority = priority;
    if (notes) updates.moderatorNotes = notes;
    if (assignToSelf) updates.assignedTo = uid;
    if (resolution !== null) {
      updates.resolution = resolution;
      if (
        targetStatus === 'resolved' ||
        targetStatus === 'dismissed'
      ) {
        updates.resolvedAt = FieldValue.serverTimestamp();
        updates.resolvedBy = uid;
      }
    }
    if (targetStatus === 'awaitingAdmin') {
      updates.referredToAdmin = true;
      updates.referredAt = FieldValue.serverTimestamp();
    }
    tx.update(reportRef, updates);
    return { before };
  });

  // Best-effort side-effects on the offending content. Failures are
  // logged but never abort the report update itself.
  if (resolution && RESOLUTION_HIDES.has(resolution)) {
    try {
      await applyContentSideEffects(result.before, resolution);
    } catch (err) {
      console.error('applyContentSideEffects failed:', sanitizeErrorMessage(err?.message || err));
    }
  }

  await writeActivityLog({
    source: 'moderator',
    actorUid: uid,
    actorRole: 'moderator',
    action: 'moderationApplyAction',
    targetType: 'content_report',
    targetId: reportId,
    beforeStatus: result.before.status || null,
    afterStatus: targetStatus,
    resolution: resolution || null,
    priority: priority || null,
    notes: notes || null,
    assignedTo: assignToSelf ? uid : result.before.assignedTo || null,
  });

  return { ok: true, reportId };
});

exports.moderationAssignReport = onCall(async (request) => {
  const { uid } = await assertModerator(request);
  const reportId = assertSafeDocId(request.data?.reportId, 'reportId');
  const assigneeUid = request.data?.assigneeUid == null
    ? null
    : assertSafeDocId(request.data.assigneeUid, 'assigneeUid');
  if (assigneeUid) {
    const target = await db.collection('users').doc(assigneeUid).get();
    if (!target.exists) {
      throw new HttpsError('not-found', 'Assignee does not exist.');
    }
    const role = String(target.data().role || '');
    if (!['moderator', 'admin'].includes(role)) {
      throw new HttpsError(
        'invalid-argument',
        'Assignee must be a moderator or admin.',
      );
    }
  }
  const reportRef = db.collection('content_reports').doc(reportId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(reportRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Report not found.');
    }
    tx.update(reportRef, {
      assignedTo: assigneeUid,
      status: assigneeUid ? 'inReview' : snap.data().status || 'open',
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  await writeActivityLog({
    source: 'moderator',
    actorUid: uid,
    actorRole: 'moderator',
    action: 'moderationAssignReport',
    targetType: 'content_report',
    targetId: reportId,
    assigneeUid: assigneeUid || null,
  });
  return { ok: true, reportId, assigneeUid };
});

exports.moderationReferToAdmin = onCall(async (request) => {
  const { uid } = await assertModerator(request);
  const reportId = assertSafeDocId(request.data?.reportId, 'reportId');
  const notes = String(request.data?.notes || '').slice(0, 2000);
  const reportRef = db.collection('content_reports').doc(reportId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(reportRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Report not found.');
    }
    const update = {
      status: 'awaitingAdmin',
      referredToAdmin: true,
      referredAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (notes) update.moderatorNotes = notes;
    tx.update(reportRef, update);
  });
  await writeActivityLog({
    source: 'moderator',
    actorUid: uid,
    actorRole: 'moderator',
    action: 'moderationReferToAdmin',
    targetType: 'content_report',
    targetId: reportId,
    notes: notes || null,
  });
  return { ok: true, reportId };
});

// =============================================================================
// Application verification — moderator / admin review of student
// scholarship applications. Writes the new status + audit fields atomically
// and pushes a notification to the applicant so they can react.
// =============================================================================

const APP_STATUSES = new Set([
  'applied',
  'pending',
  'reviewing',
  'accepted',
  'rejected',
  'awarded',
]);

function asString(value) {
  return value == null ? '' : String(value);
}

exports.verifyApplication = onCall(async (request) => {
  const { uid } = await assertModerator(request);
  const applicationId = assertSafeDocId(request.data?.applicationId, 'applicationId');
  const status = asString(request.data?.status).trim();
  if (!APP_STATUSES.has(status)) {
    throw new HttpsError(
      'invalid-argument',
      `Unknown status "${status}".`,
    );
  }
  const notes = asString(request.data?.notes).slice(0, 2000);
  const applicantMessage = asString(request.data?.applicantMessage)
    .slice(0, 1000);
  const scholarshipTitle = asString(request.data?.scholarshipTitle).trim().slice(0, 300);

  // Optional moderator-side metadata. When the moderator only wants to
  // stamp a note or escalation without changing the user-visible status,
  // they pass one of these alongside the existing status so the
  // function can persist the data atomically.
  const moderatorDocsRaw = request.data?.moderatorDocs;
  const moderatorDocs = moderatorDocsRaw && typeof moderatorDocsRaw === 'object'
    ? Object.fromEntries(
        Object.entries(moderatorDocsRaw)
          .filter(([key, value]) => /^[\w-]+$/.test(key) && value && typeof value === 'object')
          .map(([key, value]) => [key, {
            status: asString(value.status).slice(0, 32),
            note: asString(value.note).slice(0, 1000),
            reviewedBy: uid,
            reviewedAt: FieldValue.serverTimestamp(),
          }]),
      )
    : null;
  const moderationNote = asString(request.data?.moderationNote).slice(0, 2000);
  const escalatedToAdmin = request.data?.escalatedToAdmin === true;
  const escalationNote = asString(request.data?.escalationNote).slice(0, 1000);

  const topRef = db.collection('applications').doc(applicationId);
  const result = await db.runTransaction(async (tx) => {
    const snap = await tx.get(topRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Application not found.');
    }
    const before = snap.data();
    const applicantUid = asString(before.userId);
    const updates = {
      status,
      updatedAt: FieldValue.serverTimestamp(),
      reviewedBy: uid,
      reviewedAt: FieldValue.serverTimestamp(),
    };
    if (status === 'applied') {
      updates.adminAppliedAt = FieldValue.serverTimestamp();
    }
    if (status === 'reviewing') {
      updates.reviewStartedAt = FieldValue.serverTimestamp();
    }
    if (status === 'accepted' || status === 'awarded' || status === 'rejected') {
      updates.decidedAt = FieldValue.serverTimestamp();
    }
    if (notes) updates.reviewerNotes = notes;
    if (moderationNote) {
      updates.moderationNote = moderationNote;
      updates.moderationNoteBy = uid;
      updates.moderationNoteAt = FieldValue.serverTimestamp();
    }
    if (moderatorDocs) {
      updates.moderatorDocs = moderatorDocs;
    }
    if (escalatedToAdmin) {
      updates.escalatedToAdmin = true;
      updates.escalatedBy = uid;
      updates.escalatedAt = FieldValue.serverTimestamp();
      if (escalationNote) updates.escalationNote = escalationNote;
    }
    tx.update(topRef, updates);

    // Mirror to the per-user subcollection so the student sees the change.
    if (applicantUid) {
      const userRef = db.collection('users').doc(applicantUid);
      const userAppRef = userRef.collection('applications').doc(applicationId);
      tx.update(userAppRef, updates);
    }
    return { before, applicantUid };
  });

  // Push an in-app notification to the applicant outside the transaction.
  // Suppress notifications when the moderator only stamped a note —
  // that's a workspace-to-workspace update, not a status change.
  const isVisibleStatusChange = ['accepted', 'rejected', 'awarded', 'applied']
    .includes(status);
  if (result.applicantUid && isVisibleStatusChange) {
    const title = scholarshipTitle || asString(result.before.scholarshipTitle) ||
      'your scholarship';
    await db.collection('users').doc(result.applicantUid)
      .collection('notifications').add({
        type: 'application_status',
        title: 'Application status updated',
        body: applicantMessage ||
          `Your application for ${title} is now ${status}.`,
        scholarshipId: asString(result.before.scholarshipId || ''),
        applicationId,
        status,
        read: false,
        createdAt: FieldValue.serverTimestamp(),
      });
  }

  await writeActivityLog({
    source: 'moderator',
    actorUid: uid,
    actorRole: 'moderator',
    action: 'verifyApplication',
    targetType: 'application',
    targetId: applicationId,
    applicantUid: result.applicantUid || null,
    beforeStatus: result.before.status || null,
    afterStatus: status,
    notes: notes || null,
    moderationNote: moderationNote || null,
    escalatedToAdmin: escalatedToAdmin || null,
    moderatorDocs: moderatorDocs
      ? Object.keys(moderatorDocs).join(',')
      : null,
  });

  return { ok: true, applicationId, status };
});

// =============================================================================
// Document verification — moderator / admin flags a user-uploaded document
// (transcript, CV, etc.) as verified, rejected, or pending. Writes to
// users/{uid}/documents/{docId} and an activity log entry.
// =============================================================================

const DOC_STATUSES = new Set(['pending', 'verified', 'rejected']);

exports.verifyDocument = onCall(async (request) => {
  const { uid } = await assertModerator(request);
  const userId = assertSafeDocId(request.data?.userId, 'userId');
  const documentId = assertSafeDocId(request.data?.documentId, 'documentId');
  const status = asString(request.data?.status).trim();
  if (!DOC_STATUSES.has(status)) {
    throw new HttpsError(
      'invalid-argument',
      `Unknown verification status "${status}".`,
    );
  }
  const note = asString(request.data?.note).slice(0, 1000);

  const docRef = db.collection('users').doc(userId)
    .collection('documents').doc(documentId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(docRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Document not found.');
    }
    const update = {
      verificationStatus: status,
      verifiedBy: uid,
      verifiedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (note) update.verificationNote = note;
    tx.update(docRef, update);
  });

  await writeActivityLog({
    source: 'moderator',
    actorUid: uid,
    actorRole: 'moderator',
    action: 'verifyDocument',
    targetType: 'document',
    targetId: `${userId}/${documentId}`,
    ownerUid: userId,
    afterStatus: status,
    notes: note || null,
  });

  return { ok: true, userId, documentId, status };
});

// =============================================================================
// User role / suspension administration — admin only. Mirrors the writes that
// `ModeratorManagementService` performs client-side and emits an audit log
// entry so privilege changes are traceable even when the client bypasses
// the rules path.
// =============================================================================

const USER_ROLES = new Set(['user', 'moderator', 'admin']);

async function applyRoleTx(ref, targetRole, actorUid) {
  const isModerator = targetRole === 'moderator';
  const isAdmin = targetRole === 'admin';
  const updates = {
    role: targetRole,
    isAdmin,
    isModerator,
    roleUpdatedAt: FieldValue.serverTimestamp(),
    roleUpdatedBy: actorUid,
  };
  if (isModerator) {
    updates.moderatorSince = FieldValue.serverTimestamp();
  } else {
    updates.moderatorSince = FieldValue.delete();
  }
  return updates;
}

exports.setUserRole = onCall(async (request) => {
  const { uid } = await assertAdmin(request);
  const userId = assertSafeDocId(request.data?.userId, 'userId');
  const targetRole = asString(
    request.data?.targetRole ?? request.data?.role,
  ).trim();
  if (!USER_ROLES.has(targetRole)) {
    throw new HttpsError(
      'invalid-argument',
      `Unknown targetRole "${targetRole}".`,
    );
  }
  if (userId === uid && targetRole !== 'admin') {
    throw new HttpsError(
      'failed-precondition',
      'Admins cannot demote their own account.',
    );
  }
  const reason = asString(request.data?.reason).slice(0, 1000);

  const userRef = db.collection('users').doc(userId);
  const result = await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'User not found.');
    }
    const before = snap.data();
    const updates = await applyRoleTx(userRef, targetRole, uid);
    tx.update(userRef, updates);
    return { before };
  });

  await syncAuthClaimsBestEffort(
    userId,
    { role: targetRole, suspended: result.before.suspended === true },
    { revokeTokens: result.before.role !== targetRole },
  );

  await writeActivityLog({
    source: 'admin',
    actorUid: uid,
    actorRole: 'admin',
    action: 'setUserRole',
    targetType: 'user',
    targetId: userId,
    beforeRole: result.before.role || null,
    afterRole: targetRole,
    notes: reason || null,
  });

  return { ok: true, userId, role: targetRole };
});

exports.suspendUser = onCall(async (request) => {
  const { uid } = await assertAdmin(request);
  const userId = assertSafeDocId(request.data?.userId, 'userId');
  if (userId === uid) {
    throw new HttpsError(
      'failed-precondition',
      'Admins cannot suspend their own account.',
    );
  }
  const reason = asString(request.data?.reason).slice(0, 1000);

  const userRef = db.collection('users').doc(userId);
  const targetData = await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'User not found.');
    }
    tx.update(userRef, {
      suspended: true,
      suspendedAt: FieldValue.serverTimestamp(),
      suspendedBy: uid,
      suspendedReason: reason || null,
    });
    return snap.data() || {};
  });

  await syncAuthClaimsBestEffort(
    userId,
    { role: String(targetData.role || 'user'), suspended: true },
    { revokeTokens: true },
  );

  await writeActivityLog({
    source: 'admin',
    actorUid: uid,
    actorRole: 'admin',
    action: 'suspendUser',
    targetType: 'user',
    targetId: userId,
    notes: reason || null,
  });

  return { ok: true, userId, suspended: true };
});

exports.reinstateUser = onCall(async (request) => {
  const { uid } = await assertAdmin(request);
  const userId = assertSafeDocId(request.data?.userId, 'userId');

  const userRef = db.collection('users').doc(userId);
  const targetData = await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'User not found.');
    }
    tx.update(userRef, {
      suspended: false,
      suspendedAt: FieldValue.delete(),
      suspendedBy: FieldValue.delete(),
      suspendedReason: FieldValue.delete(),
      reinstatedAt: FieldValue.serverTimestamp(),
      reinstatedBy: uid,
    });
    return snap.data() || {};
  });

  await syncAuthClaimsBestEffort(userId, {
    role: String(targetData.role || 'user'),
    suspended: false,
  });

  await writeActivityLog({
    source: 'admin',
    actorUid: uid,
    actorRole: 'admin',
    action: 'reinstateUser',
    targetType: 'user',
    targetId: userId,
  });

  return { ok: true, userId, suspended: false };
});

// ----------------------------------------------------------------------------
// Admin helper: list every scholarship application across all users.
//
// The admin Applications page cannot reliably fetch this client-side. Two
// rule constraints block every reasonable strategy:
//   * `/users/{userId}` LIST invokes `isAdmin()` → `get(/users/{auth.uid})`
//     per matching document, which the rules engine rejects with
//     "Missing or insufficient permissions" for LIST queries the same way
//     it does for collectionGroup queries.
//   * The per-user `/users/{userId}/applications/{id}` rule has the same
//     `get()`-during-query problem when read via collectionGroup.
//
// The function bypasses both problems by running with the Admin SDK: it
// reads the full `/applications` collection AND every
// `/users/{uid}/applications` mirror, deduplicates by document id (the
// top-level doc wins on collisions because it carries the canonical
// review-queue fields), and returns the merged payload to the admin
// client. The result is intentionally a snapshot rather than a stream so
// the client can fall back to it once when its own listeners fail, then
// resume normal Firestore listeners afterwards.
// ----------------------------------------------------------------------------
exports.adminListApplications = onCall(async (request) => {
  const { uid, role } = await assertAdmin(request);

  const applicationsSnap = await db.collection('applications').limit(500).get();
  const usersSnap = await db.collection('users').limit(200).get();

  const mirrorDocs = [];
  await Promise.all(usersSnap.docs.map(async (userDoc) => {
    const mirrorSnap = await userDoc.ref.collection('applications').get();
    for (const mirror of mirrorSnap.docs) {
      mirrorDocs.push({ id: mirror.id, ownerUid: userDoc.id, data: mirror.data() });
    }
  }));

  // -----------------------------------------------------------------
  // Backfill missing top-level entries from per-user mirrors.
  //
  // Legacy applications were written ONLY to
  // `/users/{uid}/applications/{id}` and never reached the canonical
  // `/applications/{id}` review queue. The admin panel's live
  // `collection('applications')` subscription therefore never sees
  // them, and the rules engine blocks the obvious client-side
  // collectionGroup / LIST fallbacks.
  //
  // To permanently close the gap, copy every mirror entry that does
  // not yet have a top-level counterpart up to the canonical queue
  // so the live Firestore subscription can pick it up. The merge
  // step below marks these as `source: 'backfill'` so the admin UI
  // can distinguish them, but functionally they are first-class
  // applications from the live subscription's perspective after the
  // first invocation.
  // -----------------------------------------------------------------
  const topLevelIds = new Set(applicationsSnap.docs.map((doc) => doc.id));
  const backfilled = [];
  for (const mirror of mirrorDocs) {
    if (topLevelIds.has(mirror.id)) continue;
    const existing = mirror.data || {};
    const backfillData = {
      ...existing,
      userId: existing.userId || mirror.ownerUid,
      applicationId: existing.applicationId || mirror.id,
      ownerUid: mirror.ownerUid,
      mirroredFrom: 'adminListApplications',
      backfilledAt: FieldValue.serverTimestamp(),
    };
    await db.collection('applications').doc(mirror.id).set(backfillData);
    backfilled.push(mirror.id);
  }

  // Re-read top-level to capture the backfilled docs in the response.
  const refreshedTop = await db.collection('applications').limit(500).get();
  const topLevel = refreshedTop.docs.map((doc) => ({
    id: doc.id,
    data: doc.data(),
    source: backfilled.includes(doc.id) ? 'backfill' : 'topLevel',
  }));

  // Deduplicate by id; top-level wins.
  const byId = new Map();
  for (const mirror of mirrorDocs) {
    if (topLevelIds.has(mirror.id) || backfilled.includes(mirror.id)) continue;
    byId.set(mirror.id, {
      id: mirror.id,
      data: mirror.data,
      ownerUid: mirror.ownerUid,
      source: 'mirror',
    });
  }
  for (const top of topLevel) {
    byId.set(top.id, {
      id: top.id,
      data: top.data,
      source: top.source,
    });
  }

  return {
    ok: true,
    requestedBy: uid,
    role,
    count: byId.size,
    backfilledCount: backfilled.length,
    applications: Array.from(byId.values()),
  };
});

// ---------------------------------------------------------------------------
// Moderator-initiated application submission.
//
// Mirrors `startScholarshipTracking` so the canonical record shape is
// identical, but is callable by moderators/admins acting on behalf of an
// applicant (for example, when the applicant cannot start the application
// themselves from the device). The privileged write happens under the
// admin SDK so the firestore rules do not need to be relaxed to grant
// moderators direct write access to /applications.
// ---------------------------------------------------------------------------
exports.moderatorApplyForApplicant = onCall(async (request) => {
  const { uid } = await assertModerator(request);
  const applicantUid = assertSafeDocId(request.data?.applicantUid, 'applicantUid');
  const scholarshipId = assertSafeDocId(request.data?.scholarshipId, 'scholarshipId');

  const applicantRef = db.collection('users').doc(applicantUid);
  const scholarshipRef = db.collection('scholarships').doc(scholarshipId);
  const [applicantSnapshot, scholarshipSnapshot, documentsSnapshot] = await Promise.all([
    applicantRef.get(),
    scholarshipRef.get(),
    applicantRef.collection('documents').get(),
  ]);
  if (!applicantSnapshot.exists) {
    throw new HttpsError('not-found', 'Applicant not found.');
  }
  if (!scholarshipSnapshot.exists) {
    throw new HttpsError('not-found', 'Scholarship not found.');
  }
  const profile = applicantSnapshot.data() || {};
  const documents = Object.fromEntries(
    documentsSnapshot.docs.map((doc) => [doc.id, doc.data()]),
  );
  const scholarship = scholarshipSnapshot.data() || {};

  const applicationId = `${applicantUid}_${scholarshipId}`;
  const applicationRef = db.collection('applications').doc(applicationId);
  const userApplicationRef = applicantRef
    .collection('applications')
    .doc(applicationId);

  const outcome = await db.runTransaction(async (transaction) => {
    if ((await transaction.get(applicationRef)).exists) {
      return { created: false };
    }
    const checklist = Object.fromEntries(
      [
        'passport',
        'cv',
        'sop',
        'recommendationLetter',
        'transcript',
        'ielts',
        'researchProposal',
      ].map((id) => [id, false]),
    );
    const record = {
      applicationId,
      userId: applicantUid,
      scholarshipId,
      scholarshipTitle: String(scholarship.title || ''),
      university: String(scholarship.university || ''),
      country: String(scholarship.country || ''),
      deadline: scholarship.deadline || null,
      status: 'SUBMITTED',
      currentStep: 0,
      progress: 0,
      checklist,
      appliedDate: FieldValue.serverTimestamp(),
      lastUpdated: FieldValue.serverTimestamp(),
      submittedByModerator: uid,
      submittedByModeratorAt: FieldValue.serverTimestamp(),
      notes: '',
      adminNotes: '',
      reviewedBy: null,
      reviewedAt: null,
      profileSnapshot: profile,
      documentsSnapshot: documents,
      title: String(scholarship.title || ''),
      degree: String(scholarship.degree || ''),
      image: String(scholarship.image || ''),
    };
    transaction.set(applicationRef, record);
    transaction.set(userApplicationRef, record);
    transaction.update(scholarshipRef, {
      applicationCount: FieldValue.increment(1),
    });
    return { created: true };
  });

  // Audit log so we have a clear paper trail of the moderator action.
  await writeActivityLog({
    source: 'moderator',
    actorUid: uid,
    actorRole: 'moderator',
    action: 'moderatorApplyForApplicant',
    targetType: 'application',
    targetId: applicationId,
    applicantUid,
    scholarshipId,
    scholarshipTitle: String(scholarship.title || ''),
    created: outcome.created,
  });

  // Notify the applicant so they know a moderator submitted on their behalf.
  if (outcome.created) {
    await db.collection('users').doc(applicantUid)
      .collection('notifications').add({
        type: 'application_submitted',
        title: 'Application submitted',
        body:
          `A moderator submitted an application for ${scholarship.title} ` +
          'on your behalf.',
        scholarshipId,
        applicationId,
        status: 'SUBMITTED',
        read: false,
        createdAt: FieldValue.serverTimestamp(),
      });
  }

  return {
    applicationId,
    ok: true,
    created: outcome.created,
    submittedByModerator: uid,
  };
});

// ---------------------------------------------------------------------------
// Reference Resources admin writes.
//
// The admin Reference Resources page uploads a PDF/DOCX to Supabase Storage
// and then writes the resulting public URL into the `reference_resources`
// Firestore collection directly from the client. The matching rule in
// `firestore.rules` permits admins to `create`, `update`, and `delete`
// `reference_resources/{resourceId}` documents, so no privileged backend
// is required for that flow. `bootstrapAdminRole` (below) is still the
// one-call way for a freshly-onboarded project owner to self-promote to
// `role: 'admin'` when their `users/{uid}` doc is otherwise empty.
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Bootstrap admin role.
//
// Convenience endpoint for the project owner. On first launch, the owner's
// `users/{uid}` doc has no `role` field, so every Firestore rule gated by
// `isAdmin()` fails. Rather than ask the owner to manually edit the user doc
// in the Firebase Console, this callable lets them self-promote if their
// email matches the `ADMIN_EMAILS` allowlist (comma-separated list configured
// via `firebase functions:config set admin.emails=...` or the Functions
// environment — see README). Once they have the admin role, the regular
// client-side Firestore rule path also works for them.
//
// Safety:
//   * Rejects unauthenticated calls.
//   * Rejects if the caller already has `role: 'admin'` or `role: 'moderator'`
//     (a moderator cannot demote themselves to admin through this path).
//   * Writes the canonical `role`, `isAdmin`, `isModerator`, plus audit
//     timestamps so the existing `roleOf()` rule helper picks it up on the
//     next read.
// ---------------------------------------------------------------------------
function readAdminEmailAllowlist() {
  // Functions v2 reads from process.env. We accept either a comma-separated
  // string (preferred) or a JSON array (in case the operator sets it via
  // Firebase secrets).
  const raw = (process.env.ADMIN_EMAILS
    || process.env.FUNCTIONS_CONFIG_ADMIN_EMAILS
    || '').toString().trim();
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    if (Array.isArray(parsed)) {
      return parsed.map((v) => String(v).trim().toLowerCase()).filter(Boolean);
    }
  } catch (_) {
    // Fall through to comma-split.
  }
  return raw.split(',').map((v) => v.trim().toLowerCase()).filter(Boolean);
}

exports.bootstrapAdminRole = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Please login first.');
  }
  const uid = request.auth.uid;
  const email = String(request.auth.token?.email || '').trim().toLowerCase();
  const emailVerified = request.auth.token?.email_verified === true;
  if (!email) {
    throw new HttpsError(
      'failed-precondition',
      'No email is associated with this account.',
    );
  }
  if (!emailVerified) {
    throw new HttpsError(
      'failed-precondition',
      'Verify your email address before bootstrapping admin access.',
    );
  }
  const allowlist = readAdminEmailAllowlist();
  if (!allowlist.length || !allowlist.includes(email)) {
    throw new HttpsError(
      'permission-denied',
      'Your email is not in the admin allowlist.',
    );
  }

  const userRef = db.collection('users').doc(uid);
  const before = await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) {
      throw new HttpsError(
        'failed-precondition',
        'Sign in to the app at least once before bootstrapping your role.',
      );
    }
    const data = snap.data() || {};
    if (data.suspended === true || data.isBanned === true) {
      throw new HttpsError(
        'permission-denied',
        'Suspended or banned accounts cannot bootstrap admin privileges.',
      );
    }
    if (data.role === 'admin') {
      return { alreadyAdmin: true };
    }
    if (data.role === 'moderator') {
      throw new HttpsError(
        'failed-precondition',
        'Your account already has a moderator role. ' +
          'Ask an existing admin to promote you through the admin panel.',
      );
    }
    tx.update(userRef, {
      role: 'admin',
      isAdmin: true,
      isModerator: true,
      roleUpdatedAt: FieldValue.serverTimestamp(),
      roleUpdatedBy: uid,
      moderatorSince: data.moderatorSince || FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    return { alreadyAdmin: false };
  });

  if (!before.alreadyAdmin) {
    await syncAuthClaimsBestEffort(uid, { role: 'admin', suspended: false });
    await writeActivityLog({
      source: 'system',
      actorUid: uid,
      actorRole: 'admin',
      action: 'bootstrapAdminRole',
      targetType: 'user',
      targetId: uid,
    });
  }

  return { ok: true, role: 'admin', alreadyAdmin: before.alreadyAdmin === true };
});

// =============================================================================
// Premium activation (demo gateway)
//
// Replaces the legacy `POST /api/payment/direct-activate` flow that the Flutter
// client used to send to the now-removed Python backend. The previous backend
// endpoint has never existed in production; this Cloud Function is the single
// sanctioned path that flips `users/{uid}.subscriptionStatus` to 'premium'.
//
// Security model:
//  - Caller must be authenticated; the target uid is ALWAYS taken from
//    `request.auth.uid` — never from the request body — so a user cannot
//    grant premium to someone else.
//  - The plan id is validated against an allowlist; expiry is computed
//    server-side from the plan, so the client cannot extend arbitrarily.
//  - Every grant writes an entry to `activity_logs` so abuse is auditable.
//  - Firestore rules already block clients from writing `premium` /
//    `subscriptionStatus` / `subscriptionPlan` / `subscriptionExpiry`
//    directly, so this function is the only writer that can flip them.
//
// Idempotency:
//  - A synthetic transaction id is derived from the current server time + uid.
//  - If the user is already premium and the new expiry is not strictly in the
//    future of the existing expiry, the function is a no-op (returns
//    `alreadyPremium: true`) — preventing accidental duplicates from
//    double-taps on the "Pay Now" button.
// =============================================================================

const PREMIUM_PLANS = {
  pro_monthly: { durationDays: 30, label: 'Pro Monthly', priceBdt: 990 },
  pro_six_months: { durationDays: 180, label: 'Pro 6 Months', priceBdt: 4500 },
  pro_yearly: { durationDays: 365, label: 'Pro Yearly', priceBdt: 6990 },
  pro_lifetime: { durationDays: 365 * 100, label: 'Pro Lifetime', priceBdt: 14990 },
};

function computePremiumExpiry(planId, now = new Date()) {
  const plan = PREMIUM_PLANS[planId];
  if (!plan) return null;
  const expiry = new Date(now.getTime());
  expiry.setUTCDate(expiry.getUTCDate() + plan.durationDays);
  return expiry;
}

exports.grantPremiumDemo = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Please login first.');
  }
  if (String(process.env.ALLOW_DEMO_UPGRADES || '').trim().toLowerCase() === 'false') {
    throw new HttpsError(
      'failed-precondition',
      'Demo subscription upgrades are disabled in this environment.',
    );
  }
  const uid = request.auth.uid;

  const planId = String(request.data?.plan || '').trim();
  const planConfig = PREMIUM_PLANS[planId];
  if (!planConfig) {
    throw new HttpsError(
      'invalid-argument',
      `Unknown plan id '${planId}'. Expected one of: ${Object.keys(PREMIUM_PLANS).join(', ')}.`,
    );
  }

  const userRef = db.collection('users').doc(uid);
  const rateRef = userRef.collection('aiHub').doc('upgradeRateLimit');
  const now = new Date();
  const nowMs = now.getTime();
  const newExpiry = computePremiumExpiry(planId, now);

  const result = await db.runTransaction(async (tx) => {
    const [snap, rateSnap] = await Promise.all([
      tx.get(userRef),
      tx.get(rateRef),
    ]);
    if (!snap.exists) {
      throw new HttpsError(
        'not-found',
        'User profile is missing. Sign in to the app at least once before upgrading.',
      );
    }
    const data = snap.data() || {};
    if (data.suspended === true || data.isBanned === true) {
      throw new HttpsError(
        'permission-denied',
        'Suspended or banned accounts cannot activate subscriptions.',
      );
    }
    const existingExpiry = data.subscriptionExpiry?.toDate?.();
    const alreadyPremium =
      String(data.subscriptionStatus || '').toLowerCase() === 'premium' &&
      existingExpiry instanceof Date &&
      existingExpiry > now &&
      existingExpiry >= newExpiry;
    if (alreadyPremium) {
      return { alreadyPremium: true, expiry: existingExpiry };
    }

    const rate = rateSnap.data() || {};
    const windowStart = Number(rate.windowStartMs || 0);
    const sameWindow = nowMs - windowStart < 3600000;
    const count = sameWindow ? Number(rate.count || 0) : 0;
    if (count >= 10) {
      throw new HttpsError(
        'resource-exhausted',
        'Too many subscription requests. Please try again later.',
      );
    }

    const txId = `demo_${nowMs}_${uid}`;
    const paymentRef = userRef.collection('payments').doc(txId);

    tx.update(userRef, {
      premium: true,
      premiumUpdatedAt: FieldValue.serverTimestamp(),
      subscriptionStatus: 'premium',
      subscriptionPlan: planId,
      subscriptionStart: FieldValue.serverTimestamp(),
      subscriptionExpiry: newExpiry,
      paymentGateway: 'demo',
      lastPaymentId: txId,
      lastTransactionId: txId,
      updatedAt: FieldValue.serverTimestamp(),
    });
    tx.set(paymentRef, {
      transactionId: txId,
      provider: 'demo',
      plan: planId,
      planLabel: planConfig.label,
      amount: planConfig.priceBdt,
      currency: 'BDT',
      status: 'VALID',
      createdAt: FieldValue.serverTimestamp(),
      uid,
    });
    tx.set(rateRef, {
      windowStartMs: sameWindow ? windowStart : nowMs,
      count: count + 1,
      updatedAt: FieldValue.serverTimestamp(),
    });
    return { alreadyPremium: false, expiry: newExpiry, txId };
  });

  if (!result.alreadyPremium) {
    await writeActivityLog({
      source: 'cloud_function',
      actorUid: uid,
      actorRole: 'user',
      action: 'grantPremiumDemo',
      targetType: 'user',
      targetId: uid,
      plan: planId,
      transactionId: result.txId,
    });
  }

  return {
    status: 'PREMIUM',
    transactionId: result.txId || `existing_${uid}`,
    plan: planId,
    expiry: result.expiry.toISOString(),
    alreadyPremium: result.alreadyPremium === true,
  };
});

const PAYMENT_STATES = new Set([
  'pending',
  'processing',
  'paid',
  'failed',
  'cancelled',
  'refunded',
]);

const ALLOWED_PAYMENT_TRANSITIONS = {
  pending: new Set(['processing', 'paid', 'failed', 'cancelled']),
  processing: new Set(['paid', 'failed', 'cancelled']),
  paid: new Set(['refunded']),
  failed: new Set(),
  cancelled: new Set(),
  refunded: new Set(),
};

function assertPaymentTransition(currentState, nextState) {
  const cur = String(currentState || 'pending').trim().toLowerCase();
  const next = String(nextState || '').trim().toLowerCase();
  if (!PAYMENT_STATES.has(cur) || !PAYMENT_STATES.has(next)) {
    throw new HttpsError('invalid-argument', `Unsupported payment state '${cur}' -> '${next}'.`);
  }
  if (cur === next) return;
  const allowed = ALLOWED_PAYMENT_TRANSITIONS[cur];
  if (!allowed || !allowed.has(next)) {
    throw new HttpsError(
      'failed-precondition',
      `Invalid payment state transition '${cur}' -> '${next}'.`,
    );
  }
}

function readSslCommerzServerConfig() {
  const storeId = (typeof SSLCOMMERZ_STORE_ID.value === 'function'
    ? String(SSLCOMMERZ_STORE_ID.value() || '').trim()
    : '') || String(process.env.SSLCOMMERZ_STORE_ID || '').trim();
  const storePassword = (typeof SSLCOMMERZ_STORE_PASSWORD.value === 'function'
    ? String(SSLCOMMERZ_STORE_PASSWORD.value() || '').trim()
    : '') || String(process.env.SSLCOMMERZ_STORE_PASSWORD || '').trim();

  if (!storeId || !storePassword) {
    throw new HttpsError(
      'failed-precondition',
      'SSLCommerz credentials are not configured on the server.',
    );
  }

  const isSandbox = String(process.env.SSLCOMMERZ_IS_SANDBOX || 'true').trim().toLowerCase() === 'true';
  const baseHost = isSandbox ? 'sandbox.sslcommerz.com' : 'securepay.sslcommerz.com';
  const projectId = String(process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT || 'scholarbird-6b7f3').trim();
  const region = String(process.env.FUNCTION_REGION || 'us-central1').trim();
  const callbackBaseUrl = String(
    process.env.SSLCOMMERZ_CALLBACK_BASE_URL || `https://${region}-${projectId}.cloudfunctions.net`,
  ).trim().replace(/\/+$/, '');

  return { storeId, storePassword, isSandbox, baseHost, callbackBaseUrl };
}

async function validateSslCommerzGatewayTransaction({
  valId,
  tranId,
  minAmountBdt,
  expectedCurrency = 'BDT',
  exactAmount = false,
}) {
  const { storeId, storePassword, baseHost } = readSslCommerzServerConfig();
  const validationUrl = new URL(`https://${baseHost}/validator/api/validationserverAPI.php`);
  validationUrl.searchParams.set('val_id', valId);
  validationUrl.searchParams.set('store_id', storeId);
  validationUrl.searchParams.set('store_passwd', storePassword);
  validationUrl.searchParams.set('v', '1');
  validationUrl.searchParams.set('format', 'json');

  let payload;
  try {
    const res = await fetch(validationUrl.toString(), {
      method: 'GET',
      signal: AbortSignal.timeout(15000),
    });
    if (!res.ok) {
      throw new Error(`HTTP ${res.status}`);
    }
    payload = await res.json();
  } catch (err) {
    console.error('SSLCommerz validation error:', sanitizeErrorMessage(err?.message || err));
    throw new HttpsError('unavailable', 'Could not verify payment with gateway.');
  }

  const gatewayStatus = String(payload?.status || '').toUpperCase();
  const paidAmount = Number(payload?.amount || 0);
  const paidCurrency = String(payload?.currency || 'BDT').toUpperCase();
  const gatewayTranId = String(payload?.tran_id || '').trim();
  const gatewayStoreId = String(payload?.store_id || '').trim();

  if (!['VALID', 'VALIDATED'].includes(gatewayStatus)) {
    throw new HttpsError('failed-precondition', 'Payment was not confirmed as valid.');
  }
  if (gatewayStoreId && gatewayStoreId !== storeId) {
    throw new HttpsError('permission-denied', 'Merchant identity mismatch.');
  }
  if (!gatewayTranId || gatewayTranId !== tranId) {
    throw new HttpsError('permission-denied', 'Transaction ID mismatch.');
  }
  if (
    paidCurrency !== String(expectedCurrency || 'BDT').toUpperCase() ||
    !Number.isFinite(paidAmount) ||
    paidAmount < minAmountBdt ||
    (exactAmount && Math.abs(paidAmount - minAmountBdt) > 0.01)
  ) {
    throw new HttpsError('failed-precondition', 'Paid amount or currency does not match order total.');
  }
  return {
    gatewayStatus,
    paidAmount,
    paidCurrency,
    bankTranId: asString(payload?.bank_tran_id).slice(0, 128),
    cardType: asString(payload?.card_type).slice(0, 64),
    riskLevel: Number(payload?.risk_level || 0),
  };
}

function escapeHtml(raw) {
  return String(raw || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

async function resolvePurchaseOrderTx(tx, { uid, category, referenceId }) {
  const userRef = db.collection('users').doc(uid);
  const userSnap = await tx.get(userRef);
  if (!userSnap.exists) {
    throw new HttpsError('not-found', 'User profile is missing.');
  }
  const userData = userSnap.data() || {};
  if (userData.suspended === true || userData.isBanned === true) {
    throw new HttpsError('permission-denied', 'Suspended or banned accounts cannot make payments.');
  }

  if (category === 'pro_membership') {
    const planConfig = PREMIUM_PLANS[referenceId];
    if (!planConfig) {
      throw new HttpsError('invalid-argument', `Unknown plan id '${referenceId}'.`);
    }
    return {
      uid,
      userData,
      category,
      referenceId,
      amount: planConfig.priceBdt,
      currency: 'BDT',
      plan: referenceId,
      planLabel: planConfig.label,
    };
  }

  if (category === 'application_assistance') {
    const reqRef = db.collection('assistance_requests').doc(referenceId);
    const reqSnap = await tx.get(reqRef);
    if (!reqSnap.exists) {
      throw new HttpsError('not-found', 'Assistance request not found.');
    }
    const reqData = reqSnap.data() || {};
    if (reqData.userId !== uid) {
      throw new HttpsError('permission-denied', 'You do not own this request.');
    }
    if (String(reqData.status || 'pending_payment') !== 'pending_payment') {
      throw new HttpsError('failed-precondition', 'Assistance request is not awaiting payment.');
    }
    const svc = ASSISTANCE_SERVICES[reqData.serviceType];
    if (!svc) {
      throw new HttpsError('invalid-argument', 'Unknown assistance service type.');
    }
    return {
      uid,
      userData,
      category,
      referenceId,
      amount: svc.priceBdt,
      currency: 'BDT',
      plan: reqData.serviceType,
      planLabel: svc.label,
      orderData: reqData,
    };
  }

  if (category === 'mentor_marketplace') {
    const bookingRef = db.collection('mentor_bookings').doc(referenceId);
    const bookingSnap = await tx.get(bookingRef);
    if (!bookingSnap.exists) {
      throw new HttpsError('not-found', 'Mentor booking not found.');
    }
    const booking = bookingSnap.data() || {};
    if (booking.userId !== uid && booking.studentId !== uid) {
      throw new HttpsError('permission-denied', 'You do not own this booking.');
    }
    const curStatus = String(booking.status || 'pending_payment');
    if (curStatus !== 'pending' && curStatus !== 'pending_payment') {
      throw new HttpsError('failed-precondition', 'Mentor booking is not awaiting payment.');
    }
    let grossPrice = Number(booking.price || 0);
    let orderCurrency = String(booking.currency || 'BDT').trim().toUpperCase();
    const pkgId = String(booking.packageId || '').trim();
    if (pkgId && DOC_ID_PATTERN.test(pkgId)) {
      const pkgSnap = await tx.get(db.collection('mentor_packages').doc(pkgId));
      if (pkgSnap.exists) {
        const pkg = pkgSnap.data() || {};
        if (!booking.mentorId || pkg.mentorId === booking.mentorId) {
          const pkgPrice = Number(pkg.price || 0);
          if (Number.isFinite(pkgPrice) && pkgPrice > 0) {
            grossPrice = pkgPrice;
          }
          if (pkg.currency) {
            orderCurrency = String(pkg.currency).trim().toUpperCase();
          }
        }
      }
    }
    if (!['BDT', 'USD'].includes(orderCurrency)) {
      throw new HttpsError('invalid-argument', `Unsupported currency '${orderCurrency}'.`);
    }
    if (!Number.isFinite(grossPrice) || grossPrice <= 0) {
      throw new HttpsError('failed-precondition', 'Mentor booking price must be positive.');
    }
    return {
      uid,
      userData,
      category,
      referenceId,
      amount: grossPrice,
      currency: orderCurrency,
      plan: String(booking.packageId || 'mentor_session'),
      planLabel: String(booking.packageName || 'Mentor Session'),
      orderData: booking,
    };
  }

  throw new HttpsError('invalid-argument', `Unsupported payment category '${category}'.`);
}

async function applyVerifiedSettlementTx(tx, {
  tranId,
  uid,
  category,
  referenceId,
  plan,
  planLabel,
  valId,
  bankTranId = '',
  cardType = '',
  gatewayStatus,
  paidAmount,
  paidCurrency,
  now = new Date(),
}) {
  const userRef = db.collection('users').doc(uid);
  const payTxRef = db.collection('payment_transactions').doc(tranId);
  const userPayRef = userRef.collection('payments').doc(tranId);

  const refs = [tx.get(userRef), tx.get(payTxRef), tx.get(userPayRef)];
  if (category === 'application_assistance') {
    refs.push(tx.get(db.collection('assistance_requests').doc(referenceId)));
  } else if (category === 'mentor_marketplace') {
    refs.push(tx.get(db.collection('mentor_bookings').doc(referenceId)));
  }
  const [userSnap, payTxSnap, userPaySnap, targetSnap] = await Promise.all(refs);

  if (!userSnap.exists) {
    throw new HttpsError('not-found', 'User profile is missing.');
  }
  const userData = userSnap.data() || {};
  if (userData.suspended === true || userData.isBanned === true) {
    throw new HttpsError('permission-denied', 'Account is suspended or banned.');
  }

  const existingTx = payTxSnap.exists ? (payTxSnap.data() || {}) : null;
  if (existingTx?.status === 'paid' || (userPaySnap.exists && (userPaySnap.data()?.status === 'paid' || userPaySnap.data()?.status === 'VALID' || userPaySnap.data()?.status === 'VALIDATED'))) {
    const existingExpiry = userData.subscriptionExpiry?.toDate?.();
    return {
      alreadyProcessed: true,
      status: 'paid',
      expiry: existingExpiry instanceof Date ? existingExpiry : null,
    };
  }
  if (existingTx) {
    assertPaymentTransition(existingTx.status || 'pending', 'paid');
  }

  const receiptBase = {
    transactionId: tranId,
    valId,
    bankTranId,
    cardType,
    category,
    referenceId,
    plan: String(plan || existingTx?.plan || referenceId),
    planLabel: String(planLabel || existingTx?.planLabel || referenceId),
    provider: 'sslcommerz',
    amount: paidAmount,
    currency: paidCurrency,
    status: 'paid',
    gatewayStatus,
    uid,
    settledAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };

  let expiryOut = null;
  let platformFee = 0;
  let mentorPayout = 0;
  let targetStatus = 'paid';

  if (category === 'pro_membership') {
    const planId = String(plan || referenceId);
    const existingExpiry = userData.subscriptionExpiry?.toDate?.();
    const isActivePro =
      String(userData.subscriptionStatus || '').toLowerCase() === 'premium' &&
      existingExpiry instanceof Date &&
      existingExpiry > now;
    const baseDate = isActivePro ? existingExpiry : now;
    expiryOut = computePremiumExpiry(planId, baseDate);
    if (!expiryOut) {
      throw new HttpsError('invalid-argument', `Unknown plan id '${planId}'.`);
    }
    const userUpdates = {
      premium: true,
      premiumUpdatedAt: FieldValue.serverTimestamp(),
      subscriptionStatus: 'premium',
      subscriptionPlan: planId,
      subscriptionExpiry: expiryOut,
      paymentGateway: 'sslcommerz',
      lastPaymentId: valId,
      lastTransactionId: tranId,
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (!isActivePro || !userData.subscriptionStart) {
      userUpdates.subscriptionStart = FieldValue.serverTimestamp();
    }
    tx.update(userRef, userUpdates);
  } else if (category === 'application_assistance') {
    if (!targetSnap?.exists) {
      throw new HttpsError('not-found', 'Assistance request not found.');
    }
    const cur = targetSnap.data() || {};
    if (cur.status !== 'pending_payment') {
      return { alreadyProcessed: true, status: cur.status };
    }
    tx.update(db.collection('assistance_requests').doc(referenceId), {
      status: 'paid',
      paymentProvider: 'sslcommerz',
      transactionId: tranId,
      updatedAt: FieldValue.serverTimestamp(),
    });
  } else if (category === 'mentor_marketplace') {
    if (!targetSnap?.exists) {
      throw new HttpsError('not-found', 'Mentor booking not found.');
    }
    const cur = targetSnap.data() || {};
    if (cur.status !== 'pending' && cur.status !== 'pending_payment') {
      return { alreadyProcessed: true, status: cur.status };
    }
    const grossPrice = Number(existingTx?.amount || cur.price || paidAmount);
    const commissionRate = 0.15;
    platformFee = Number((grossPrice * commissionRate).toFixed(2));
    mentorPayout = Number((grossPrice - platformFee).toFixed(2));
    targetStatus = 'confirmed';
    tx.update(db.collection('mentor_bookings').doc(referenceId), {
      status: 'confirmed',
      price: grossPrice,
      commissionRate,
      platformFee,
      mentorPayout,
      transactionId: tranId,
      paymentProvider: 'sslcommerz',
      updatedAt: FieldValue.serverTimestamp(),
    });
  } else {
    throw new HttpsError('invalid-argument', `Unsupported payment category '${category}'.`);
  }

  tx.set(
    payTxRef,
    {
      ...receiptBase,
      createdAt: existingTx?.createdAt || FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  tx.set(
    userPayRef,
    {
      ...receiptBase,
      createdAt: userPaySnap.exists ? (userPaySnap.data()?.createdAt || FieldValue.serverTimestamp()) : FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  return {
    alreadyProcessed: false,
    status: 'paid',
    targetStatus,
    expiry: expiryOut,
    platformFee,
    mentorPayout,
  };
}

exports.createPaymentSession = onCall(
  { secrets: [SSLCOMMERZ_STORE_ID, SSLCOMMERZ_STORE_PASSWORD] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const uid = request.auth.uid;
    const category = String(request.data?.category || '').trim().toLowerCase();
    const referenceId = assertSafeDocId(request.data?.referenceId, 'referenceId');
    const idempotencyKey = request.data?.idempotencyKey
      ? assertSafeDocId(request.data.idempotencyKey, 'idempotencyKey')
      : null;

    if (
      request.data?.currency !== undefined &&
      request.data?.currency !== null &&
      !['BDT', 'USD'].includes(String(request.data.currency).trim().toUpperCase())
    ) {
      throw new HttpsError('invalid-argument', 'Unsupported currency.');
    }

    const { storeId, storePassword, isSandbox, baseHost, callbackBaseUrl } = readSslCommerzServerConfig();
    const now = new Date();
    const nowMs = now.getTime();
    const userRef = db.collection('users').doc(uid);
    const rateRef = userRef.collection('aiHub').doc('paymentRateLimit');
    const idemRef = idempotencyKey
      ? userRef.collection('paymentIdempotency').doc(idempotencyKey)
      : null;

    // Step 1: Validate order, enforce rate limits & idempotency, and persist pending ledger before gateway call.
    const prepared = await db.runTransaction(async (tx) => {
      const reads = [
        resolvePurchaseOrderTx(tx, { uid, category, referenceId }),
        tx.get(rateRef),
      ];
      if (idemRef) reads.push(tx.get(idemRef));
      const [order, rateSnap, idemSnap] = await Promise.all(reads);

      if (
        request.data?.currency !== undefined &&
        request.data?.currency !== null &&
        String(request.data.currency).trim().toUpperCase() !== order.currency
      ) {
        throw new HttpsError('invalid-argument', `Currency must be ${order.currency} for this order.`);
      }

      if (
        request.data?.amount !== undefined &&
        request.data?.amount !== null &&
        Math.abs(Number(request.data.amount) - order.amount) > 0.01
      ) {
        throw new HttpsError(
          'invalid-argument',
          'Client-supplied amount does not match authoritative server pricing.',
        );
      }

      if (idemSnap?.exists) {
        const existingIdem = idemSnap.data() || {};
        const prevTranId = String(existingIdem.transactionId || '').trim();
        if (prevTranId) {
          const prevTxSnap = await tx.get(db.collection('payment_transactions').doc(prevTranId));
          if (prevTxSnap.exists) {
            const prevTx = prevTxSnap.data() || {};
            if (prevTx.status === 'paid') {
              throw new HttpsError(
                'failed-precondition',
                'Payment for this idempotency key has already completed.',
              );
            }
            if (prevTx.status === 'pending') {
              throw new HttpsError(
                'aborted',
                'Payment session initialization is already in progress. Please retry in a moment.',
              );
            }
            if (prevTx.status === 'processing' && prevTx.checkoutUrl) {
              return {
                replay: true,
                transactionId: prevTranId,
                checkoutUrl: prevTx.checkoutUrl,
                sessionKey: prevTx.sessionKey || '',
                amount: prevTx.amount,
                currency: prevTx.currency,
                status: prevTx.status,
              };
            }
          }
        }
      }

      const rate = rateSnap.data() || {};
      const windowStart = Number(rate.windowStartMs || 0);
      const sameWindow = nowMs - windowStart < 3600000;
      const count = sameWindow ? Number(rate.count || 0) : 0;
      if (count >= 20) {
        throw new HttpsError('resource-exhausted', 'Too many payment initiation requests. Please try again later.');
      }

      const tranId = `SB_${nowMs}_${crypto.randomUUID().replace(/-/g, '').slice(0, 10)}`;
      const txDoc = {
        transactionId: tranId,
        uid,
        category,
        referenceId,
        plan: order.plan,
        planLabel: order.planLabel,
        amount: order.amount,
        currency: order.currency,
        provider: 'sslcommerz',
        status: 'pending',
        isSandbox,
        idempotencyKey: idempotencyKey || null,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      };

      tx.set(db.collection('payment_transactions').doc(tranId), txDoc);
      tx.set(userRef.collection('payments').doc(tranId), txDoc);
      tx.set(rateRef, {
        windowStartMs: sameWindow ? windowStart : nowMs,
        count: count + 1,
        updatedAt: FieldValue.serverTimestamp(),
      });
      if (idemRef) {
        tx.set(idemRef, {
          transactionId: tranId,
          category,
          referenceId,
          createdAt: FieldValue.serverTimestamp(),
        });
      }

      return {
        replay: false,
        tranId,
        order,
      };
    });

    if (prepared.replay) {
      return {
        ok: true,
        replay: true,
        transactionId: prepared.transactionId,
        checkoutUrl: prepared.checkoutUrl,
        sessionKey: prepared.sessionKey,
        amount: prepared.amount,
        currency: prepared.currency,
        category,
        referenceId,
        status: prepared.status,
        isSandbox,
      };
    }

    const { tranId, order } = prepared;
    const txRef = db.collection('payment_transactions').doc(tranId);
    const userPayRef = userRef.collection('payments').doc(tranId);

    const form = new URLSearchParams({
      store_id: storeId,
      store_passwd: storePassword,
      total_amount: String(order.amount.toFixed(2)),
      currency: order.currency,
      tran_id: tranId,
      success_url: `${callbackBaseUrl}/sslcommerzCallback?mode=success&tran_id=${encodeURIComponent(tranId)}`,
      fail_url: `${callbackBaseUrl}/sslcommerzCallback?mode=fail&tran_id=${encodeURIComponent(tranId)}`,
      cancel_url: `${callbackBaseUrl}/sslcommerzCallback?mode=cancel&tran_id=${encodeURIComponent(tranId)}`,
      ipn_url: `${callbackBaseUrl}/sslcommerzIpn`,
      shipping_method: 'NO',
      product_name: order.planLabel,
      product_category: category,
      product_profile: 'non-physical-goods',
      cus_name: String(order.userData.name || order.userData.displayName || 'ScholarBird Student').slice(0, 50),
      cus_email: String(order.userData.email || request.auth.token?.email || 'student@scholarbird.app').slice(0, 50),
      cus_add1: String(order.userData.country || 'Dhaka').slice(0, 50),
      cus_city: 'Dhaka',
      cus_country: String(order.userData.country || 'Bangladesh').slice(0, 50),
      cus_phone: String(order.userData.phone || '+8801700000000').slice(0, 20),
      value_a: uid,
      value_b: category,
      value_c: referenceId,
    });

    let gatewayPayload;
    try {
      const res = await fetch(`https://${baseHost}/gwprocess/v4/api.php`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: form.toString(),
        signal: AbortSignal.timeout(15000),
      });
      if (!res.ok) {
        throw new Error(`HTTP ${res.status}`);
      }
      gatewayPayload = await res.json();
    } catch (err) {
      console.error('SSLCommerz session init error:', sanitizeErrorMessage(err?.message || err));
      await Promise.all([
        txRef.update({ status: 'failed', failureReason: 'gateway_unreachable', updatedAt: FieldValue.serverTimestamp() }),
        userPayRef.update({ status: 'failed', updatedAt: FieldValue.serverTimestamp() }),
      ]);
      throw new HttpsError('unavailable', 'Unable to initiate payment session with SSLCommerz.');
    }

    const gatewayStatus = String(gatewayPayload?.status || '').toUpperCase();
    const checkoutUrl = String(gatewayPayload?.GatewayPageURL || '').trim();
    const sessionKey = asString(gatewayPayload?.sessionkey).slice(0, 128);
    if (gatewayStatus !== 'SUCCESS' || !checkoutUrl) {
      const reason = sanitizeErrorMessage(gatewayPayload?.failedreason || 'session_init_rejected');
      await Promise.all([
        txRef.update({ status: 'failed', failureReason: reason, updatedAt: FieldValue.serverTimestamp() }),
        userPayRef.update({ status: 'failed', updatedAt: FieldValue.serverTimestamp() }),
      ]);
      throw new HttpsError('failed-precondition', 'SSLCommerz did not return a checkout URL.');
    }

    // Transition pending -> processing inside a transaction so a concurrent early IPN
    // settling pending -> paid is never overwritten back to processing.
    await db.runTransaction(async (tx) => {
      const fresh = await tx.get(txRef);
      const curStatus = fresh.exists ? String(fresh.data()?.status || 'pending') : 'pending';
      const patch = {
        sessionKey,
        checkoutUrl,
        updatedAt: FieldValue.serverTimestamp(),
      };
      if (curStatus === 'pending') {
        patch.status = 'processing';
      }
      tx.update(txRef, patch);
      tx.set(
        userPayRef,
        curStatus === 'pending'
          ? { status: 'processing', sessionKey, updatedAt: FieldValue.serverTimestamp() }
          : { sessionKey, updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
    });

    await writeActivityLog({
      source: 'cloud_function',
      actorUid: uid,
      actorRole: 'user',
      action: 'createPaymentSession',
      targetType: 'payment_transaction',
      targetId: tranId,
      category,
      referenceId,
      amountBdt: order.amount,
      isSandbox,
    });

    return {
      ok: true,
      replay: false,
      transactionId: tranId,
      checkoutUrl,
      sessionKey,
      amount: order.amount,
      currency: order.currency,
      category,
      referenceId,
      status: 'processing',
      isSandbox,
    };
  },
);

exports.sslcommerzIpn = onRequest(
  { secrets: [SSLCOMMERZ_STORE_ID, SSLCOMMERZ_STORE_PASSWORD] },
  async (req, res) => {
    if (req.method !== 'POST') {
      res.status(405).json({ ok: false, error: 'Method not allowed' });
      return;
    }

    let body = req.body;
    if (typeof body === 'string') {
      body = Object.fromEntries(new URLSearchParams(body));
    }
    body = body && typeof body === 'object' ? body : {};

    const rawTranId = String(body.tran_id || '').trim();
    const ipnStatus = String(body.status || '').trim().toUpperCase();
    const valId = String(body.val_id || '').trim();
    const ipnStoreId = String(body.store_id || '').trim();

    if (!rawTranId || !DOC_ID_PATTERN.test(rawTranId)) {
      res.status(400).json({ ok: false, error: 'Invalid tran_id' });
      return;
    }

    let serverCfg;
    try {
      serverCfg = readSslCommerzServerConfig();
    } catch (err) {
      res.status(503).json({ ok: false, error: 'Gateway not configured' });
      return;
    }

    if (ipnStoreId && ipnStoreId !== serverCfg.storeId) {
      res.status(403).json({ ok: false, error: 'Merchant identity mismatch' });
      return;
    }

    const txRef = db.collection('payment_transactions').doc(rawTranId);
    const txSnap = await txRef.get();
    if (!txSnap.exists) {
      res.status(404).json({ ok: false, error: 'Transaction not found' });
      return;
    }
    const txData = txSnap.data() || {};

    if (txData.status === 'paid') {
      res.status(200).json({ ok: true, alreadyProcessed: true, status: 'paid' });
      return;
    }

    if (['FAILED', 'EXPIRED', 'UNATTEMPTED'].includes(ipnStatus) || ipnStatus === 'CANCELLED') {
      const nextState = ipnStatus === 'CANCELLED' ? 'cancelled' : 'failed';
      try {
        await db.runTransaction(async (tx) => {
          const fresh = await tx.get(txRef);
          const cur = fresh.data() || {};
          if (cur.status === 'paid' || cur.status === 'refunded') {
            throw new HttpsError('failed-precondition', 'Cannot fail or cancel settled transaction.');
          }
          if (cur.status === nextState) return;
          assertPaymentTransition(cur.status, nextState);
          tx.update(txRef, {
            status: nextState,
            gatewayStatus: ipnStatus,
            updatedAt: FieldValue.serverTimestamp(),
          });
          tx.set(
            db.collection('users').doc(cur.uid).collection('payments').doc(rawTranId),
            { status: nextState, gatewayStatus: ipnStatus, updatedAt: FieldValue.serverTimestamp() },
            { merge: true },
          );
        });
        await writeActivityLog({
          source: 'sslcommerz_ipn',
          actorUid: txData.uid,
          actorRole: 'system',
          action: 'sslcommerzIpnNonSuccess',
          targetType: 'payment_transaction',
          targetId: rawTranId,
          afterStatus: nextState,
        });
        res.status(200).json({ ok: true, transactionId: rawTranId, status: nextState });
      } catch (err) {
        res.status(409).json({ ok: false, error: sanitizeErrorMessage(err?.message || err) });
      }
      return;
    }

    const ipnCurrency = String(body.currency || '').trim().toUpperCase();
    if (ipnCurrency && ipnCurrency !== String(txData.currency || 'BDT').toUpperCase()) {
      res.status(400).json({ ok: false, error: 'Currency mismatch' });
      return;
    }

    if (!['VALID', 'VALIDATED'].includes(ipnStatus) || !valId || valId.length > 128) {
      res.status(400).json({ ok: false, error: 'Unsupported IPN status or missing val_id' });
      return;
    }

    let validated;
    try {
      validated = await validateSslCommerzGatewayTransaction({
        valId,
        tranId: rawTranId,
        minAmountBdt: Number(txData.amount || 0),
        expectedCurrency: String(txData.currency || 'BDT'),
        exactAmount: true,
      });
    } catch (err) {
      const statusCode = err.code === 'permission-denied' ? 403 : 400;
      res.status(statusCode).json({ ok: false, error: sanitizeErrorMessage(err?.message || err) });
      return;
    }

    try {
      const outcome = await db.runTransaction((tx) =>
        applyVerifiedSettlementTx(tx, {
          tranId: rawTranId,
          uid: txData.uid,
          category: txData.category,
          referenceId: txData.referenceId,
          plan: txData.plan,
          planLabel: txData.planLabel,
          valId,
          bankTranId: validated.bankTranId,
          cardType: validated.cardType,
          gatewayStatus: validated.gatewayStatus,
          paidAmount: validated.paidAmount,
          paidCurrency: validated.paidCurrency,
        }),
      );

      if (!outcome.alreadyProcessed) {
        await writeActivityLog({
          source: 'sslcommerz_ipn',
          actorUid: txData.uid,
          actorRole: 'system',
          action: 'sslcommerzIpnSettled',
          targetType: 'payment_transaction',
          targetId: rawTranId,
          category: txData.category,
          referenceId: txData.referenceId,
          amountBdt: validated.paidAmount,
        });
      }
      res.status(200).json({
        ok: true,
        transactionId: rawTranId,
        status: outcome.status,
        alreadyProcessed: outcome.alreadyProcessed,
      });
    } catch (err) {
      const statusCode = err.code === 'failed-precondition' ? 409 : 400;
      res.status(statusCode).json({ ok: false, error: sanitizeErrorMessage(err?.message || err) });
    }
  },
);

exports.sslcommerzCallback = onRequest((req, res) => {
  // Redirect endpoints are strictly informational; never grant entitlements or mutate
  // subscription/service records from browser query/form callback payloads alone.
  const source = { ...(req.query || {}), ...(req.body && typeof req.body === 'object' ? req.body : {}) };
  const mode = String(source.mode || 'status').trim().toLowerCase();
  const tranId = escapeHtml(String(source.tran_id || '').slice(0, 64));
  const heading = mode === 'success'
    ? 'Payment Submitted for Verification'
    : mode === 'cancel'
      ? 'Payment Cancelled'
      : mode === 'fail'
        ? 'Payment Failed'
        : 'Payment Status';
  const guidance = mode === 'success'
    ? 'Return to the ScholarBird app and tap Refresh Status. Access activates automatically once server-side IPN verification completes.'
    : 'Return to the ScholarBird app to retry payment or review your order status.';

  res.status(200).type('html').send(
    `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>${heading} - ScholarBird</title>` +
    '<meta name="viewport" content="width=device-width,initial-scale=1">' +
    '<style>body{font-family:system-ui,-apple-system,sans-serif;max-width:520px;margin:48px auto;padding:24px;color:#0f172a;line-height:1.5}' +
    '.card{border:1px solid #cbd5e1;border-radius:12px;padding:24px;background:#f8fafc}</style></head>' +
    `<body><div class="card"><h1>${heading}</h1><p>${guidance}</p>` +
    (tranId ? `<p><strong>Reference:</strong> <code>${tranId}</code></p>` : '') +
    '</div></body></html>',
  );
});

exports.getPaymentTransactionStatus = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Please login first.');
  }
  const uid = request.auth.uid;
  const tranId = assertSafeDocId(request.data?.transactionId, 'transactionId');

  const txSnap = await db.collection('payment_transactions').doc(tranId).get();
  if (txSnap.exists) {
    const data = txSnap.data() || {};
    if (data.uid !== uid) {
      const callerSnap = await db.collection('users').doc(uid).get();
      const callerData = callerSnap.exists ? (callerSnap.data() || {}) : {};
      const role = String(callerData.role || '');
      if (
        !['admin', 'moderator'].includes(role) ||
        callerData.suspended === true ||
        callerData.isBanned === true
      ) {
        throw new HttpsError('permission-denied', 'You do not have access to this transaction.');
      }
    }
    return {
      ok: true,
      transactionId: tranId,
      status: String(data.status || 'pending'),
      category: String(data.category || ''),
      referenceId: String(data.referenceId || ''),
      amount: Number(data.amount || 0),
      currency: String(data.currency || 'BDT'),
      provider: String(data.provider || 'sslcommerz'),
      isSandbox: data.isSandbox === true,
    };
  }

  const userPaySnap = await db.collection('users').doc(uid).collection('payments').doc(tranId).get();
  if (!userPaySnap.exists) {
    throw new HttpsError('not-found', 'Payment transaction not found.');
  }
  const p = userPaySnap.data() || {};
  return {
    ok: true,
    transactionId: tranId,
    status: String(p.status || 'pending').toLowerCase() === 'valid' ? 'paid' : String(p.status || 'pending'),
    category: String(p.category || 'pro_membership'),
    referenceId: String(p.referenceId || p.plan || ''),
    amount: Number(p.amount || 0),
    currency: String(p.currency || 'BDT'),
    provider: String(p.provider || 'sslcommerz'),
    isSandbox: p.isSandbox === true,
  };
});

exports.processPaymentRefund = onCall(
  { secrets: [SSLCOMMERZ_STORE_ID, SSLCOMMERZ_STORE_PASSWORD] },
  async (request) => {
    const { uid: adminUid } = await assertAdmin(request);
    const tranId = assertSafeDocId(request.data?.transactionId, 'transactionId');
    const reason = asString(request.data?.reason).trim().slice(0, 500) || 'Admin refund';
    const txRef = db.collection('payment_transactions').doc(tranId);
    const preSnap = await txRef.get();
    if (!preSnap.exists) {
      throw new HttpsError('not-found', 'Payment transaction not found.');
    }
    const txData = preSnap.data() || {};
    assertPaymentTransition(txData.status, 'refunded');
    if (txData.status !== 'paid') {
      throw new HttpsError('failed-precondition', 'Only paid transactions can be refunded.');
    }

    const bankTranId = String(txData.bankTranId || '').trim();
    const refundAmount = Number(txData.amount || 0);
    let refundRefId = '';

    if (bankTranId && request.data?.skipGatewayApi !== true) {
      const { storeId, storePassword, baseHost } = readSslCommerzServerConfig();
      const refundUrl = new URL(`https://${baseHost}/validator/api/merchantTransIDvalidationAPI.php`);
      refundUrl.searchParams.set('bank_tran_id', bankTranId);
      refundUrl.searchParams.set('refund_amount', String(refundAmount.toFixed(2)));
      refundUrl.searchParams.set('refund_remarks', reason);
      refundUrl.searchParams.set('store_id', storeId);
      refundUrl.searchParams.set('store_passwd', storePassword);
      refundUrl.searchParams.set('v', '1');
      refundUrl.searchParams.set('format', 'json');
      try {
        const res = await fetch(refundUrl.toString(), {
          method: 'GET',
          signal: AbortSignal.timeout(15000),
        });
        if (!res.ok) {
          throw new Error(`HTTP ${res.status}`);
        }
        const payload = await res.json();
        const status = String(payload?.status || '').toUpperCase();
        if (!['SUCCESS', 'VALID', 'REFUNDED'].includes(status)) {
          throw new Error(`Gateway refund status ${status || 'UNKNOWN'}`);
        }
        refundRefId = asString(payload?.refund_ref_id).slice(0, 128);
      } catch (err) {
        console.error('SSLCommerz refund error:', sanitizeErrorMessage(err?.message || err));
        throw new HttpsError('unavailable', 'SSLCommerz refund request failed.');
      }
    }

    await db.runTransaction(async (tx) => {
      const fresh = await tx.get(txRef);
      if (!fresh.exists) {
        throw new HttpsError('not-found', 'Payment transaction not found.');
      }
      const cur = fresh.data() || {};
      if (cur.status === 'refunded') return;
      assertPaymentTransition(cur.status, 'refunded');

      const ownerRef = db.collection('users').doc(cur.uid);
      const ownerPayRef = ownerRef.collection('payments').doc(tranId);
      const targetRef = cur.category === 'application_assistance' && cur.referenceId
        ? db.collection('assistance_requests').doc(cur.referenceId)
        : cur.category === 'mentor_marketplace' && cur.referenceId
          ? db.collection('mentor_bookings').doc(cur.referenceId)
          : null;
      const [ownerSnap, targetSnap] = await Promise.all([
        tx.get(ownerRef),
        targetRef ? tx.get(targetRef) : Promise.resolve(null),
      ]);

      if (cur.category === 'pro_membership' && ownerSnap.exists) {
        const ownerData = ownerSnap.data() || {};
        if (ownerData.lastTransactionId === tranId) {
          tx.update(ownerRef, {
            premium: false,
            subscriptionStatus: 'free',
            subscriptionPlan: null,
            subscriptionExpiry: null,
            subscriptionCancelledAt: FieldValue.serverTimestamp(),
            updatedAt: FieldValue.serverTimestamp(),
          });
        }
      } else if (targetRef && targetSnap?.exists) {
        tx.update(targetRef, { status: 'refunded', updatedAt: FieldValue.serverTimestamp() });
      }

      tx.update(txRef, {
        status: 'refunded',
        refundReason: reason,
        refundRefId,
        refundedBy: adminUid,
        refundedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
      tx.set(
        ownerPayRef,
        {
          status: 'refunded',
          refundReason: reason,
          refundRefId,
          refundedAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    });

    await writeActivityLog({
      source: 'admin',
      actorUid: adminUid,
      actorRole: 'admin',
      action: 'processPaymentRefund',
      targetType: 'payment_transaction',
      targetId: tranId,
      ownerUid: txData.uid,
      category: txData.category,
      referenceId: txData.referenceId,
      notes: reason,
    });

    return { ok: true, transactionId: tranId, status: 'refunded', refundRefId };
  },
);

exports.verifySslCommerzPayment = onCall(
  { secrets: [SSLCOMMERZ_STORE_ID, SSLCOMMERZ_STORE_PASSWORD] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const uid = request.auth.uid;
    const planId = String(request.data?.plan || '').trim();
    const planConfig = PREMIUM_PLANS[planId];
    if (!planConfig) {
      throw new HttpsError('invalid-argument', `Unknown plan id '${planId}'.`);
    }
    const valId = String(request.data?.valId || '').trim();
    const tranId = assertSafeDocId(request.data?.tranId, 'tranId');
    if (!valId || valId.length > 128) {
      throw new HttpsError('invalid-argument', 'valId is required.');
    }

    const { gatewayStatus, paidAmount, paidCurrency, bankTranId, cardType } =
      await validateSslCommerzGatewayTransaction({
        valId,
        tranId,
        minAmountBdt: planConfig.priceBdt,
      });

    const txOutcome = await db.runTransaction((tx) =>
      applyVerifiedSettlementTx(tx, {
        tranId,
        uid,
        category: 'pro_membership',
        referenceId: planId,
        plan: planId,
        planLabel: planConfig.label,
        valId,
        bankTranId,
        cardType,
        gatewayStatus,
        paidAmount,
        paidCurrency,
      }),
    );

    if (!txOutcome.alreadyProcessed) {
      await writeActivityLog({
        source: 'cloud_function',
        actorUid: uid,
        actorRole: 'user',
        action: 'verifySslCommerzPayment',
        targetType: 'user',
        targetId: uid,
        plan: planId,
        transactionId: tranId,
      });
    }

    const expiryIso = txOutcome.expiry instanceof Date
      ? txOutcome.expiry.toISOString()
      : computePremiumExpiry(planId, new Date()).toISOString();

    return {
      status: 'PREMIUM',
      transactionId: tranId,
      plan: planId,
      expiry: expiryIso,
      alreadyProcessed: txOutcome.alreadyProcessed,
    };
  },
);

// =============================================================================
// submitContentReport
// =============================================================================
const REPORT_REASON_DEFAULT_PRIORITY = {
  scam: 'high',
  harassment: 'high',
  impersonation: 'high',
  misinformation: 'medium',
  inappropriate: 'medium',
  spam: 'low',
  other: 'low',
};

const REPORT_CONTENT_TYPES = new Set([
  'scholarship',
  'mentor',
  'mentorPackage',
  'mentorReview',
  'reference',
  'communityPost',
  'communityComment',
  'user',
]);

exports.submitContentReport = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Please login first.');
  }
  const uid = request.auth.uid;
  const contentType = String(request.data?.contentType || '').trim();
  const rawContentId = request.data?.contentId;
  const contentId = rawContentId == null || String(rawContentId).trim() === ''
    ? null
    : assertSafeDocId(rawContentId, 'contentId');
  const reason = String(request.data?.reason || 'other').trim();
  const description = String(request.data?.description || '').trim();

  if (!REPORT_CONTENT_TYPES.has(contentType)) {
    throw new HttpsError('invalid-argument', `Unsupported contentType "${contentType}".`);
  }
  if (!Object.prototype.hasOwnProperty.call(REPORT_REASON_DEFAULT_PRIORITY, reason)) {
    throw new HttpsError('invalid-argument', `Unsupported reason "${reason}".`);
  }
  if (description.length < 10 || description.length > 1000) {
    throw new HttpsError(
      'invalid-argument',
      'Description must be between 10 and 1000 characters.',
    );
  }

  const userRef = db.collection('users').doc(uid);
  const rateRef = userRef.collection('aiHub').doc('reportRateLimit');
  const ref = db.collection('content_reports').doc();
  const priority = REPORT_REASON_DEFAULT_PRIORITY[reason] || 'low';
  const nowMs = Date.now();

  await db.runTransaction(async (tx) => {
    const [userSnap, rateSnap] = await Promise.all([
      tx.get(userRef),
      tx.get(rateRef),
    ]);
    const userData = userSnap.data() || {};
    if (userData.suspended === true || userData.isBanned === true) {
      throw new HttpsError('permission-denied', 'Suspended accounts cannot submit reports.');
    }
    const rate = rateSnap.data() || {};
    const windowStart = Number(rate.windowStartMs || 0);
    const sameWindow = nowMs - windowStart < 3600000;
    const count = sameWindow ? Number(rate.count || 0) : 0;
    if (count >= 15) {
      throw new HttpsError(
        'resource-exhausted',
        'Report submission rate limit exceeded. Please try again later.',
      );
    }
    tx.set(rateRef, {
      windowStartMs: sameWindow ? windowStart : nowMs,
      count: count + 1,
      updatedAt: FieldValue.serverTimestamp(),
    });
    tx.set(ref, {
      id: ref.id,
      reporterId: uid,
      contentType,
      contentId,
      reason,
      description,
      status: 'open',
      priority,
      referredToAdmin: false,
      resolution: null,
      resolvedAt: null,
      resolvedBy: null,
      assignedTo: null,
      moderatorNotes: '',
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  await writeActivityLog({
    source: 'user',
    actorUid: uid,
    actorRole: 'user',
    action: 'submitContentReport',
    targetType: 'content_report',
    targetId: ref.id,
    contentType,
    reason,
  });
  return { ok: true, reportId: ref.id, priority };
});

// =============================================================================
// cancelSubscription
// =============================================================================
exports.cancelSubscription = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Please login first.');
  }
  const uid = request.auth.uid;
  const userRef = db.collection('users').doc(uid);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'User profile not found.');
    }
    const data = snap.data() || {};
    if (data.isBanned === true) {
      throw new HttpsError('permission-denied', 'Account is banned.');
    }
    tx.update(userRef, {
      premium: false,
      subscriptionStatus: 'free',
      subscriptionPlan: null,
      subscriptionExpiry: null,
      subscriptionCancelledAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  await writeActivityLog({
    source: 'cloud_function',
    actorUid: uid,
    actorRole: 'user',
    action: 'cancelSubscription',
    targetType: 'user',
    targetId: uid,
  });
  return { ok: true, status: 'free' };
});

// =============================================================================
// aiGenerate
// =============================================================================
// Server-side proxy for Gemini requests so no API key is ever bundled into
// mobile, web, or desktop client artifacts. Uses Firebase Secrets Manager
// (`GEMINI_API_KEY`) with local environment fallback during emulator tests.
// =============================================================================

const GEMINI_MODELS = ['gemini-3.8-flash', 'gemini-3.8-flash-lite', 'gemini-3.5-flash'];
const MAX_AI_PROMPT_CHARS = 32000;
const AI_RATE_LIMIT_MAX_PER_MIN = 20;
const ALLOWED_AI_RESPONSE_MIME_TYPES = new Set(['', 'text/plain', 'application/json']);

function resolveGeminiApiKey() {
  const fromSecret = typeof GEMINI_API_KEY.value === 'function'
    ? String(GEMINI_API_KEY.value() || '').trim()
    : '';
  const fromEnv = String(
    process.env.GEMINI_API_KEY || process.env.GOOGLE_API_KEY || '',
  ).trim();
  const key = fromSecret || fromEnv;
  if (!key || key === 'YOUR_KEY') return '';
  return key;
}

function isTransientGeminiStatus(status, message) {
  if (status === 429 || status === 503) return true;
  const lower = String(message || '').toLowerCase();
  return lower.includes('503') ||
    lower.includes('unavailable') ||
    lower.includes('high demand');
}

async function assertAiEntitlementAndRateLimit(uid) {
  const userRef = db.collection('users').doc(uid);
  const rateRef = userRef.collection('aiHub').doc('rateLimit');
  const nowMs = Date.now();

  await db.runTransaction(async (tx) => {
    const [userSnap, rateSnap] = await Promise.all([
      tx.get(userRef),
      tx.get(rateRef),
    ]);
    if (!userSnap.exists) {
      throw new HttpsError('not-found', 'User profile not found.');
    }
    const user = userSnap.data() || {};
    if (user.suspended === true || user.isBanned === true) {
      throw new HttpsError(
        'permission-denied',
        'Account is suspended or banned.',
      );
    }
    const role = String(user.role || 'user').toLowerCase();
    const isStaff = role === 'admin' || role === 'moderator';
    if (!isStaff) {
      const expiry = user.subscriptionExpiry?.toDate?.();
      const status = String(user.subscriptionStatus || 'free').toLowerCase();
      if (status !== 'premium' || (expiry && expiry.getTime() <= nowMs)) {
        throw new HttpsError(
          'permission-denied',
          'Active Pro subscription required for AI generation.',
        );
      }
    }

    const rate = rateSnap.data() || {};
    const windowStart = Number(rate.windowStartMs || 0);
    const sameWindow = nowMs - windowStart < 60000;
    const count = sameWindow ? Number(rate.count || 0) : 0;
    if (count >= AI_RATE_LIMIT_MAX_PER_MIN) {
      throw new HttpsError(
        'resource-exhausted',
        'AI rate limit exceeded (20 requests/minute). Please try again shortly.',
      );
    }
    tx.set(rateRef, {
      windowStartMs: sameWindow ? windowStart : nowMs,
      count: count + 1,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
}

exports.aiGenerate = onCall(
  { secrets: [GEMINI_API_KEY] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }

    const action = String(request.data?.action || 'generate').trim().toLowerCase();
    if (action !== 'generate' && action !== 'status') {
      throw new HttpsError(
        'invalid-argument',
        `Unsupported AI action '${action}'.`,
      );
    }
    const apiKey = resolveGeminiApiKey();

    if (action === 'status') {
      const userSnap = await db.collection('users').doc(request.auth.uid).get();
      const userData = userSnap.data() || {};
      if (userData.suspended === true || userData.isBanned === true) {
        throw new HttpsError('permission-denied', 'Account is suspended or banned.');
      }
      return {
        ok: true,
        configured: Boolean(apiKey),
        models: GEMINI_MODELS,
      };
    }

    if (!apiKey) {
      throw new HttpsError(
        'failed-precondition',
        'Gemini AI is not configured on the server. Set GEMINI_API_KEY in Firebase Functions secrets.',
      );
    }

    const prompt = String(request.data?.prompt || '').trim();
    if (!prompt) {
      throw new HttpsError('invalid-argument', 'A prompt is required.');
    }
    if (prompt.length > MAX_AI_PROMPT_CHARS) {
      throw new HttpsError(
        'invalid-argument',
        `Prompt exceeds maximum length of ${MAX_AI_PROMPT_CHARS} characters.`,
      );
    }

    const responseMimeType = String(request.data?.responseMimeType || '').trim();
    if (!ALLOWED_AI_RESPONSE_MIME_TYPES.has(responseMimeType)) {
      throw new HttpsError(
        'invalid-argument',
        `Unsupported responseMimeType '${responseMimeType}'.`,
      );
    }

    const imageBase64 = typeof request.data?.imageBase64 === 'string'
      ? request.data.imageBase64.trim()
      : '';
    const imageMimeType = String(request.data?.imageMimeType || 'image/jpeg')
      .trim()
      .toLowerCase();
    const ALLOWED_IMAGE_MIMES = new Set(['image/jpeg', 'image/png', 'image/webp']);
    if (imageBase64) {
      if (imageBase64.length > 5500000) {
        throw new HttpsError('invalid-argument', 'Notice image exceeds 4 MB limit.');
      }
      if (!ALLOWED_IMAGE_MIMES.has(imageMimeType)) {
        throw new HttpsError('invalid-argument', `Unsupported imageMimeType '${imageMimeType}'.`);
      }
    }

    await assertAiEntitlementAndRateLimit(request.auth.uid);

    const parts = [{ text: prompt }];
    if (imageBase64) {
      parts.push({
        inlineData: {
          mimeType: imageMimeType,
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
      ...(responseMimeType
        ? { generationConfig: { responseMimeType } }
        : {}),
    };

    const startedAt = Date.now();
    let lastError = 'Upstream AI request failed';
    let lastTransient = false;

    for (const model of GEMINI_MODELS) {
      for (let attempt = 0; attempt < 2; attempt++) {
        try {
          const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`;
          const res = await fetch(url, {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: JSON.stringify(body),
            signal: AbortSignal.timeout(25000),
          });
          const payload = await res.json().catch(() => ({}));
          if (!res.ok) {
            const msg = sanitizeErrorMessage(payload?.error?.message || `HTTP ${res.status}`);
            lastError = msg;
            lastTransient = isTransientGeminiStatus(res.status, msg);
            if (!lastTransient || attempt === 1) break;
            await new Promise((r) => setTimeout(r, (attempt + 1) * 1000));
            continue;
          }

          const parts = payload?.candidates?.[0]?.content?.parts || [];
          const generatedText = parts
            .map((p) => (typeof p?.text === 'string' ? p.text : ''))
            .join('');
          const latencyMs = Date.now() - startedAt;

          // Record lightweight usage telemetry without blocking the response.
          const safeModelKey = model.replace(/[^a-zA-Z0-9_-]/g, '_');
          db.collection('users')
            .doc(request.auth.uid)
            .collection('aiHub')
            .doc('usageStats')
            .set(
              {
                totalRequests: FieldValue.increment(1),
                successfulRequests: FieldValue.increment(1),
                lastLatencyMs: latencyMs,
                lastModel: model,
                lastUsedAt: FieldValue.serverTimestamp(),
                modelsUsed: { [safeModelKey]: FieldValue.increment(1) },
              },
              { merge: true },
            )
            .catch(() => null);

          return {
            ok: true,
            text: generatedText,
            model,
            latencyMs,
          };
        } catch (err) {
          lastError = sanitizeErrorMessage(err?.message || err || 'Network error');
          lastTransient = isTransientGeminiStatus(0, lastError);
          if (!lastTransient || attempt === 1) break;
          await new Promise((r) => setTimeout(r, (attempt + 1) * 1000));
        }
      }
    }

    const failedLatencyMs = Date.now() - startedAt;
    db.collection('users')
      .doc(request.auth.uid)
      .collection('aiHub')
      .doc('usageStats')
      .set(
        {
          totalRequests: FieldValue.increment(1),
          failedRequests: FieldValue.increment(1),
          lastLatencyMs: failedLatencyMs,
          lastUsedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      )
      .catch(() => null);

    throw new HttpsError(
      lastTransient ? 'unavailable' : 'internal',
      lastTransient
        ? 'Gemini is temporarily busy. Please try again in a moment.'
        : `Gemini could not complete the request: ${lastError}`,
    );
  },
);

// =============================================================================
// Paid Application Assistance & Mentor Booking Payment Verification
// =============================================================================

const ASSISTANCE_SERVICES = {
  guidance: { label: 'Application Guidance', priceBdt: 1500 },
  document_prep: { label: 'Document Preparation', priceBdt: 2000 },
  sop_review: { label: 'SOP Review', priceBdt: 1200 },
  full_review: { label: 'Application Review', priceBdt: 2500 },
};

const ASSISTANCE_TRANSITIONS = new Set([
  'paid',
  'in_review',
  'completed',
  'cancelled',
  'refunded',
]);

exports.createAssistanceRequest = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Please login first.');
  }
  const uid = request.auth.uid;
  const serviceType = String(request.data?.serviceType || '').trim().toLowerCase();
  const svc = ASSISTANCE_SERVICES[serviceType];
  if (!svc) {
    throw new HttpsError('invalid-argument', `Unsupported serviceType '${serviceType}'.`);
  }
  const scholarshipId = request.data?.scholarshipId
    ? assertSafeDocId(request.data.scholarshipId, 'scholarshipId')
    : '';
  const scholarshipTitle = asString(request.data?.scholarshipTitle).trim().slice(0, 200);
  const notes = asString(request.data?.notes).trim().slice(0, 2000);

  const userSnap = await db.collection('users').doc(uid).get();
  if (!userSnap.exists) {
    throw new HttpsError('not-found', 'User profile not found.');
  }
  const userData = userSnap.data() || {};
  if (userData.suspended === true || userData.isBanned === true) {
    throw new HttpsError('permission-denied', 'Account is suspended or banned.');
  }

  const ref = db.collection('assistance_requests').doc();
  await ref.set({
    id: ref.id,
    userId: uid,
    userEmail: String(userData.email || request.auth.token?.email || ''),
    serviceType,
    serviceLabel: svc.label,
    scholarshipId,
    scholarshipTitle,
    notes,
    amountBdt: svc.priceBdt,
    currency: 'BDT',
    status: 'pending_payment',
    paymentProvider: '',
    transactionId: '',
    assignedStaffUid: '',
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });

  await writeActivityLog({
    source: 'user',
    actorUid: uid,
    actorRole: 'user',
    action: 'createAssistanceRequest',
    targetType: 'assistance_request',
    targetId: ref.id,
    serviceType,
    amountBdt: svc.priceBdt,
  });

  return {
    ok: true,
    requestId: ref.id,
    userId: uid,
    serviceType,
    amountBdt: svc.priceBdt,
    status: 'pending_payment',
  };
});

exports.confirmAssistancePayment = onCall(
  { secrets: [SSLCOMMERZ_STORE_ID, SSLCOMMERZ_STORE_PASSWORD] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const uid = request.auth.uid;
    const requestId = assertSafeDocId(request.data?.requestId, 'requestId');
    const valId = String(request.data?.valId || '').trim();
    const tranId = assertSafeDocId(request.data?.tranId, 'tranId');
    if (!valId || valId.length > 128) {
      throw new HttpsError('invalid-argument', 'valId is required.');
    }

    const reqRef = db.collection('assistance_requests').doc(requestId);
    const reqSnap = await reqRef.get();
    if (!reqSnap.exists) {
      throw new HttpsError('not-found', 'Assistance request not found.');
    }
    const reqData = reqSnap.data() || {};
    if (reqData.userId !== uid) {
      throw new HttpsError('permission-denied', 'You do not own this request.');
    }
    const svc = ASSISTANCE_SERVICES[reqData.serviceType] || { priceBdt: Number(reqData.amountBdt || 0), label: 'Application Assistance' };

    const { gatewayStatus, paidAmount, paidCurrency, bankTranId, cardType } =
      await validateSslCommerzGatewayTransaction({
        valId,
        tranId,
        minAmountBdt: svc.priceBdt,
      });

    const outcome = await db.runTransaction((tx) =>
      applyVerifiedSettlementTx(tx, {
        tranId,
        uid,
        category: 'application_assistance',
        referenceId: requestId,
        plan: reqData.serviceType,
        planLabel: svc.label,
        valId,
        bankTranId,
        cardType,
        gatewayStatus,
        paidAmount,
        paidCurrency,
      }),
    );

    if (!outcome.alreadyProcessed) {
      await writeActivityLog({
        source: 'cloud_function',
        actorUid: uid,
        actorRole: 'user',
        action: 'confirmAssistancePayment',
        targetType: 'assistance_request',
        targetId: requestId,
        transactionId: tranId,
      });
    }

    return {
      ok: true,
      requestId,
      status: outcome.status || 'paid',
      transactionId: tranId,
      alreadyProcessed: outcome.alreadyProcessed === true,
    };
  },
);

exports.updateAssistanceRequestStatus = onCall(async (request) => {
  const { uid, role } = await assertModerator(request);
  const requestId = assertSafeDocId(request.data?.requestId, 'requestId');
  const nextStatus = String(request.data?.status || '').trim().toLowerCase();
  if (!ASSISTANCE_TRANSITIONS.has(nextStatus)) {
    throw new HttpsError('invalid-argument', `Unsupported status '${nextStatus}'.`);
  }
  if ((nextStatus === 'paid' || nextStatus === 'refunded') && role !== 'admin') {
    throw new HttpsError('permission-denied', 'Admin access required for billing overrides.');
  }

  const reqRef = db.collection('assistance_requests').doc(requestId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(reqRef);
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Assistance request not found.');
    }
    const curStatus = String(snap.data()?.status || 'pending_payment');
    if (curStatus === 'pending_payment' && (nextStatus === 'in_review' || nextStatus === 'completed')) {
      throw new HttpsError(
        'failed-precondition',
        'Unpaid assistance requests cannot enter fulfillment before verified payment.',
      );
    }
    tx.update(reqRef, {
      status: nextStatus,
      assignedStaffUid: uid,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  await writeActivityLog({
    source: role,
    actorUid: uid,
    actorRole: role,
    action: 'updateAssistanceRequestStatus',
    targetType: 'assistance_request',
    targetId: requestId,
    afterStatus: nextStatus,
  });

  return { ok: true, requestId, status: nextStatus };
});

exports.confirmMentorBookingPayment = onCall(
  { secrets: [SSLCOMMERZ_STORE_ID, SSLCOMMERZ_STORE_PASSWORD] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const uid = request.auth.uid;
    const bookingId = assertSafeDocId(request.data?.bookingId, 'bookingId');
    const valId = String(request.data?.valId || '').trim();
    const tranId = assertSafeDocId(request.data?.tranId, 'tranId');
    if (!valId || valId.length > 128) {
      throw new HttpsError('invalid-argument', 'valId is required.');
    }

    const bookingRef = db.collection('mentor_bookings').doc(bookingId);
    const bookingSnap = await bookingRef.get();
    if (!bookingSnap.exists) {
      throw new HttpsError('not-found', 'Mentor booking not found.');
    }
    const booking = bookingSnap.data() || {};
    if (booking.userId !== uid && booking.studentId !== uid) {
      throw new HttpsError('permission-denied', 'You do not own this booking.');
    }

    let grossPrice = Number(booking.price || 0);
    const pkgId = String(booking.packageId || '').trim();
    if (pkgId && DOC_ID_PATTERN.test(pkgId)) {
      const pkgSnap = await db.collection('mentor_packages').doc(pkgId).get();
      if (pkgSnap.exists) {
        const pkg = pkgSnap.data() || {};
        if (!booking.mentorId || pkg.mentorId === booking.mentorId) {
          const pkgPrice = Number(pkg.price || 0);
          if (Number.isFinite(pkgPrice) && pkgPrice > 0) {
            grossPrice = pkgPrice;
          }
        }
      }
    }

    const { gatewayStatus, paidAmount, paidCurrency, bankTranId, cardType } =
      await validateSslCommerzGatewayTransaction({
        valId,
        tranId,
        minAmountBdt: grossPrice,
      });

    const outcome = await db.runTransaction((tx) =>
      applyVerifiedSettlementTx(tx, {
        tranId,
        uid,
        category: 'mentor_marketplace',
        referenceId: bookingId,
        plan: String(booking.packageId || 'mentor_session'),
        planLabel: String(booking.packageName || 'Mentor Session'),
        valId,
        bankTranId,
        cardType,
        gatewayStatus,
        paidAmount,
        paidCurrency,
      }),
    );

    const commissionRate = 0.15;
    const platformFee = outcome.platformFee || Number((grossPrice * commissionRate).toFixed(2));
    const mentorPayout = outcome.mentorPayout || Number((grossPrice - platformFee).toFixed(2));

    if (!outcome.alreadyProcessed) {
      await writeActivityLog({
        source: 'cloud_function',
        actorUid: uid,
        actorRole: 'user',
        action: 'confirmMentorBookingPayment',
        targetType: 'mentor_booking',
        targetId: bookingId,
        transactionId: tranId,
        platformFee,
        mentorPayout,
      });
    }

    return {
      ok: true,
      bookingId,
      status: outcome.targetStatus || 'confirmed',
      platformFee,
      mentorPayout,
      alreadyProcessed: outcome.alreadyProcessed === true,
    };
  },
);

// =============================================================================
// Private Supabase Document Storage Service (Signed URLs & Ownership Bridge)
// =============================================================================

const DOCUMENTS_BUCKET = 'documents';
const MAX_DOCUMENT_BYTES = 10 * 1024 * 1024; // 10 MB
const SIGNED_UPLOAD_TTL_SECONDS = 300; // 5 minutes
const SIGNED_DOWNLOAD_TTL_SECONDS = 120; // 2 minutes
const DOC_RATE_LIMIT_MAX_PER_HOUR = 30;

const ALLOWED_DOCUMENT_TYPES = new Set([
  'passport',
  'nationalId',
  'cv',
  'sop',
  'transcript',
  'degreeCertificate',
  'englishProficiency',
  'recommendationLetter',
  'other',
]);

const DOCUMENT_MIME_EXTENSION_MAP = {
  'application/pdf': ['.pdf'],
  'image/png': ['.png'],
  'image/jpeg': ['.jpg', '.jpeg'],
};

function resolveSupabaseServerConfig() {
  const secretUrl = typeof SUPABASE_URL_SECRET.value === 'function'
    ? String(SUPABASE_URL_SECRET.value() || '').trim()
    : '';
  const url = (secretUrl || process.env.SUPABASE_URL || '').trim().replace(/\/+$/, '');
  const secretRoleKey = typeof SUPABASE_SERVICE_ROLE_KEY.value === 'function'
    ? String(SUPABASE_SERVICE_ROLE_KEY.value() || '').trim()
    : '';
  const serviceRoleKey = (secretRoleKey || process.env.SUPABASE_SERVICE_ROLE_KEY || '').trim();
  return { url, serviceRoleKey };
}

function validateAndSanitizeDocumentFile(fileName, contentType, fileSize) {
  const rawName = asString(fileName).trim();
  if (!rawName || rawName.length > 180) {
    throw new HttpsError('invalid-argument', 'A valid fileName is required.');
  }
  if (rawName.includes('..') || rawName.includes('/') || rawName.includes('\\') || rawName.includes('\0')) {
    throw new HttpsError('invalid-argument', 'Invalid filename: path traversal characters are forbidden.');
  }

  const mime = asString(contentType).trim().toLowerCase();
  const allowedExts = DOCUMENT_MIME_EXTENSION_MAP[mime];
  if (!allowedExts) {
    throw new HttpsError(
      'invalid-argument',
      'Unsupported document contentType. Allowed: application/pdf, image/png, image/jpeg.',
    );
  }

  const lowerName = rawName.toLowerCase();
  if (!allowedExts.some((ext) => lowerName.endsWith(ext))) {
    throw new HttpsError(
      'invalid-argument',
      `Filename extension does not match MIME type ${mime}.`,
    );
  }

  const size = Number(fileSize);
  if (!Number.isFinite(size) || size <= 0 || size > MAX_DOCUMENT_BYTES) {
    throw new HttpsError(
      'invalid-argument',
      `Document fileSize must be between 1 byte and ${MAX_DOCUMENT_BYTES} bytes.`,
    );
  }

  let safeName = rawName.replace(/[^A-Za-z0-9._-]/g, '_').replace(/^[._-]+/, '');
  if (!safeName || safeName.length > 120) {
    safeName = `document${allowedExts[0]}`;
  }
  return { safeName, mime, size };
}

function assertValidOwnerScopedStoragePath(rawPath, ownerUid, documentType = null) {
  const normalized = asString(rawPath).trim().replace(/^\/+/, '');
  if (!normalized || normalized.includes('..') || normalized.includes('\\') || normalized.includes('\0')) {
    throw new HttpsError('invalid-argument', 'Invalid document storagePath.');
  }
  const segments = normalized.split('/');
  if (segments.length < 3 || segments.some((s) => !s || s === '.' || s === '..')) {
    throw new HttpsError('invalid-argument', 'Malformed storagePath hierarchy.');
  }
  if (segments[0] !== ownerUid) {
    throw new HttpsError('permission-denied', 'storagePath does not match document owner.');
  }
  if (documentType && segments[1] !== documentType) {
    throw new HttpsError('invalid-argument', 'storagePath does not match documentType.');
  }
  return normalized;
}

function extractLegacyDocumentsStoragePath(downloadUrl) {
  const raw = asString(downloadUrl).trim();
  if (!raw) return null;
  const marker = '/storage/v1/object/public/documents/';
  const idx = raw.indexOf(marker);
  if (idx === -1) return null;
  const after = raw.slice(idx + marker.length).split('?')[0];
  try {
    return decodeURIComponent(after);
  } catch {
    return null;
  }
}

function encodeStoragePathForRest(storagePath) {
  return storagePath.split('/').map((seg) => encodeURIComponent(seg)).join('/');
}

function resolveSupabaseAbsoluteUrl(baseUrl, maybeRelativePath) {
  const raw = asString(maybeRelativePath).trim();
  if (!raw) return '';
  if (raw.startsWith('https://') || raw.startsWith('http://')) {
    return raw;
  }
  if (raw.startsWith('/storage/v1/')) {
    return `${baseUrl}${raw}`;
  }
  if (raw.startsWith('/')) {
    return `${baseUrl}/storage/v1${raw}`;
  }
  return `${baseUrl}/storage/v1/${raw}`;
}

async function assertActiveDocumentUserAndRateLimit(uid, { applyRateLimit = true } = {}) {
  const userRef = db.collection('users').doc(uid);
  const rateRef = userRef.collection('aiHub').doc('docRateLimit');
  const nowMs = Date.now();

  let userData = null;
  await db.runTransaction(async (tx) => {
    const [userSnap, rateSnap] = await Promise.all([
      tx.get(userRef),
      applyRateLimit ? tx.get(rateRef) : Promise.resolve(null),
    ]);
    if (!userSnap.exists) {
      throw new HttpsError('not-found', 'User profile not found.');
    }
    const u = userSnap.data() || {};
    if (u.suspended === true || u.isBanned === true) {
      throw new HttpsError('permission-denied', 'Account is suspended or banned.');
    }
    userData = u;

    if (applyRateLimit && rateSnap) {
      const rate = rateSnap.data() || {};
      const windowStart = Number(rate.windowStartMs || 0);
      const sameWindow = nowMs - windowStart < 3600000;
      const count = sameWindow ? Number(rate.count || 0) : 0;
      if (count >= DOC_RATE_LIMIT_MAX_PER_HOUR) {
        throw new HttpsError(
          'resource-exhausted',
          'Document operation limit exceeded. Please try again later.',
        );
      }
      tx.set(rateRef, {
        windowStartMs: sameWindow ? windowStart : nowMs,
        count: count + 1,
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
  });
  return userData || {};
}

exports.createDocumentUploadUrl = onCall(
  { secrets: [SUPABASE_URL_SECRET, SUPABASE_SERVICE_ROLE_KEY] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const uid = assertSafeDocId(request.auth.uid, 'uid');
    await assertActiveDocumentUserAndRateLimit(uid, { applyRateLimit: true });

    const documentType = asString(request.data?.documentType).trim();
    if (!ALLOWED_DOCUMENT_TYPES.has(documentType)) {
      throw new HttpsError('invalid-argument', `Unsupported documentType '${documentType}'.`);
    }

    const { safeName, mime, size } = validateAndSanitizeDocumentFile(
      request.data?.fileName,
      request.data?.contentType,
      request.data?.fileSize,
    );

    const { url, serviceRoleKey } = resolveSupabaseServerConfig();
    if (!url || !serviceRoleKey) {
      throw new HttpsError(
        'failed-precondition',
        'Supabase private storage credentials are not configured on the server.',
      );
    }

    const nonce = Math.random().toString(36).slice(2, 10);
    const storagePath = `${uid}/${documentType}/${Date.now()}-${nonce}-${safeName}`;
    const encodedPath = encodeStoragePathForRest(storagePath);

    let payload;
    try {
      const res = await fetch(`${url}/storage/v1/object/upload/sign/${DOCUMENTS_BUCKET}/${encodedPath}`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          apikey: serviceRoleKey,
          Authorization: `Bearer ${serviceRoleKey}`,
        },
        body: JSON.stringify({ expiresIn: SIGNED_UPLOAD_TTL_SECONDS }),
        signal: AbortSignal.timeout(15000),
      });
      payload = await res.json().catch(() => ({}));
      if (!res.ok) {
        throw new Error(payload?.message || payload?.error || `HTTP ${res.status}`);
      }
    } catch (err) {
      console.error('createDocumentUploadUrl failed:', sanitizeErrorMessage(err?.message || err));
      throw new HttpsError('unavailable', 'Could not authorize private document upload.');
    }

    const signedUploadUrl = resolveSupabaseAbsoluteUrl(url, payload?.url || payload?.signedURL);
    if (!signedUploadUrl) {
      throw new HttpsError('internal', 'Storage server did not return a signed upload URL.');
    }

    await writeActivityLog({
      source: 'document_storage',
      actorUid: uid,
      actorRole: 'user',
      action: 'createDocumentUploadUrl',
      targetType: 'document',
      targetId: `${uid}/${documentType}`,
      storagePath,
      fileSize: size,
      contentType: mime,
    });

    return {
      ok: true,
      bucket: DOCUMENTS_BUCKET,
      documentType,
      storagePath,
      signedUploadUrl,
      token: asString(payload?.token || ''),
      contentType: mime,
      fileSize: size,
      fileName: safeName,
      expiresInSeconds: SIGNED_UPLOAD_TTL_SECONDS,
    };
  },
);

exports.finalizeDocumentUpload = onCall(
  { secrets: [SUPABASE_URL_SECRET, SUPABASE_SERVICE_ROLE_KEY] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const uid = assertSafeDocId(request.auth.uid, 'uid');
    await assertActiveDocumentUserAndRateLimit(uid, { applyRateLimit: false });

    const documentType = asString(request.data?.documentType).trim();
    if (!ALLOWED_DOCUMENT_TYPES.has(documentType)) {
      throw new HttpsError('invalid-argument', `Unsupported documentType '${documentType}'.`);
    }

    const storagePath = assertValidOwnerScopedStoragePath(
      request.data?.storagePath,
      uid,
      documentType,
    );
    const { safeName, mime, size } = validateAndSanitizeDocumentFile(
      request.data?.fileName,
      request.data?.contentType,
      request.data?.fileSize,
    );

    const { url, serviceRoleKey } = resolveSupabaseServerConfig();
    if (!url || !serviceRoleKey) {
      throw new HttpsError(
        'failed-precondition',
        'Supabase private storage credentials are not configured on the server.',
      );
    }

    // Verify object actually exists in private bucket before persisting metadata.
    const encodedPath = encodeStoragePathForRest(storagePath);
    try {
      const verifyRes = await fetch(`${url}/storage/v1/object/info/${DOCUMENTS_BUCKET}/${encodedPath}`, {
        method: 'GET',
        headers: {
          apikey: serviceRoleKey,
          Authorization: `Bearer ${serviceRoleKey}`,
        },
        signal: AbortSignal.timeout(15000),
      });
      if (!verifyRes.ok) {
        throw new HttpsError(
          'failed-precondition',
          'Uploaded document object could not be verified in private storage.',
        );
      }
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      console.error('finalizeDocumentUpload verify error:', sanitizeErrorMessage(err?.message || err));
      throw new HttpsError('unavailable', 'Could not verify uploaded document in private storage.');
    }

    const docRef = db.collection('users').doc(uid).collection('documents').doc(documentType);
    const prevSnap = await docRef.get();
    const prevData = prevSnap.exists ? prevSnap.data() || {} : {};
    const prevPath = asString(prevData.storagePath).trim() ||
      extractLegacyDocumentsStoragePath(prevData.downloadUrl);

    await docRef.set(
      {
        documentType,
        storageBucket: DOCUMENTS_BUCKET,
        storagePath,
        fileName: safeName,
        contentType: mime,
        fileSize: size,
        isPrivateStorage: true,
        downloadUrl: FieldValue.delete(),
        verificationStatus: 'pending',
        uploadedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    // Best-effort cleanup of replaced prior private object belonging to same owner.
    if (prevPath && prevPath !== storagePath && prevPath.startsWith(`${uid}/`)) {
      fetch(`${url}/storage/v1/object/${DOCUMENTS_BUCKET}/${encodeStoragePathForRest(prevPath)}`, {
        method: 'DELETE',
        headers: {
          apikey: serviceRoleKey,
          Authorization: `Bearer ${serviceRoleKey}`,
        },
        signal: AbortSignal.timeout(10000),
      }).catch(() => null);
    }

    await writeActivityLog({
      source: 'document_storage',
      actorUid: uid,
      actorRole: 'user',
      action: 'finalizeDocumentUpload',
      targetType: 'document',
      targetId: `${uid}/${documentType}`,
      storagePath,
      fileSize: size,
      contentType: mime,
    });

    return {
      ok: true,
      documentType,
      storageBucket: DOCUMENTS_BUCKET,
      storagePath,
      fileName: safeName,
      contentType: mime,
      fileSize: size,
      isPrivateStorage: true,
    };
  },
);

exports.getDocumentSignedDownloadUrl = onCall(
  { secrets: [SUPABASE_URL_SECRET, SUPABASE_SERVICE_ROLE_KEY] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const callerUid = assertSafeDocId(request.auth.uid, 'uid');
    const callerData = await assertActiveDocumentUserAndRateLimit(callerUid, { applyRateLimit: true });

    const ownerUid = request.data?.ownerUid
      ? assertSafeDocId(request.data.ownerUid, 'ownerUid')
      : callerUid;
    const documentType = assertSafeDocId(request.data?.documentType, 'documentType');

    const role = String(callerData.role || 'user').toLowerCase();
    const isStaff = role === 'admin' || role === 'moderator';
    if (ownerUid !== callerUid && !isStaff) {
      throw new HttpsError('permission-denied', 'You are not authorized to access this document.');
    }

    const docRef = db.collection('users').doc(ownerUid).collection('documents').doc(documentType);
    const snap = await docRef.get();
    if (!snap.exists) {
      throw new HttpsError('not-found', 'Document record not found.');
    }
    const data = snap.data() || {};
    const rawPath = asString(data.storagePath).trim() ||
      extractLegacyDocumentsStoragePath(data.downloadUrl);
    if (!rawPath) {
      throw new HttpsError('failed-precondition', 'Document storage path is missing.');
    }
    const storagePath = assertValidOwnerScopedStoragePath(rawPath, ownerUid);

    const { url, serviceRoleKey } = resolveSupabaseServerConfig();
    if (!url || !serviceRoleKey) {
      throw new HttpsError(
        'failed-precondition',
        'Supabase private storage credentials are not configured on the server.',
      );
    }

    let payload;
    try {
      const res = await fetch(
        `${url}/storage/v1/object/sign/${DOCUMENTS_BUCKET}/${encodeStoragePathForRest(storagePath)}`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            apikey: serviceRoleKey,
            Authorization: `Bearer ${serviceRoleKey}`,
          },
          body: JSON.stringify({ expiresIn: SIGNED_DOWNLOAD_TTL_SECONDS }),
          signal: AbortSignal.timeout(15000),
        },
      );
      payload = await res.json().catch(() => ({}));
      if (!res.ok) {
        throw new Error(payload?.message || payload?.error || `HTTP ${res.status}`);
      }
    } catch (err) {
      console.error('getDocumentSignedDownloadUrl failed:', sanitizeErrorMessage(err?.message || err));
      throw new HttpsError('unavailable', 'Could not generate temporary download link.');
    }

    const signedUrl = resolveSupabaseAbsoluteUrl(url, payload?.signedURL || payload?.signedUrl || payload?.url);
    if (!signedUrl) {
      throw new HttpsError('internal', 'Storage server returned an empty signed download URL.');
    }

    await writeActivityLog({
      source: 'document_storage',
      actorUid: callerUid,
      actorRole: isStaff ? role : 'user',
      action: 'getDocumentSignedDownloadUrl',
      targetType: 'document',
      targetId: `${ownerUid}/${documentType}`,
      ownerUid,
    });

    return {
      ok: true,
      signedUrl,
      expiresInSeconds: SIGNED_DOWNLOAD_TTL_SECONDS,
      fileName: asString(data.fileName || `${documentType}.pdf`),
      contentType: asString(data.contentType || 'application/pdf'),
      storagePath,
    };
  },
);

exports.deleteUserDocument = onCall(
  { secrets: [SUPABASE_URL_SECRET, SUPABASE_SERVICE_ROLE_KEY] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please login first.');
    }
    const callerUid = assertSafeDocId(request.auth.uid, 'uid');
    const callerData = await assertActiveDocumentUserAndRateLimit(callerUid, { applyRateLimit: true });

    const ownerUid = request.data?.ownerUid
      ? assertSafeDocId(request.data.ownerUid, 'ownerUid')
      : callerUid;
    const documentType = assertSafeDocId(request.data?.documentType, 'documentType');

    const role = String(callerData.role || 'user').toLowerCase();
    const isAdmin = role === 'admin';
    if (ownerUid !== callerUid && !isAdmin) {
      throw new HttpsError('permission-denied', 'You are not authorized to delete this document.');
    }

    const docRef = db.collection('users').doc(ownerUid).collection('documents').doc(documentType);
    const snap = await docRef.get();
    if (!snap.exists) {
      return { ok: true, deleted: false, documentType };
    }
    const data = snap.data() || {};
    const rawPath = asString(data.storagePath).trim() ||
      extractLegacyDocumentsStoragePath(data.downloadUrl);

    if (rawPath) {
      const storagePath = assertValidOwnerScopedStoragePath(rawPath, ownerUid);
      const { url, serviceRoleKey } = resolveSupabaseServerConfig();
      if (!url || !serviceRoleKey) {
        throw new HttpsError(
          'failed-precondition',
          'Supabase private storage credentials are not configured on the server.',
        );
      }
      try {
        const res = await fetch(
          `${url}/storage/v1/object/${DOCUMENTS_BUCKET}/${encodeStoragePathForRest(storagePath)}`,
          {
            method: 'DELETE',
            headers: {
              apikey: serviceRoleKey,
              Authorization: `Bearer ${serviceRoleKey}`,
            },
            signal: AbortSignal.timeout(15000),
          },
        );
        if (!res.ok && res.status !== 404) {
          const payload = await res.json().catch(() => ({}));
          throw new Error(payload?.message || payload?.error || `HTTP ${res.status}`);
        }
      } catch (err) {
        console.error('deleteUserDocument storage delete error:', sanitizeErrorMessage(err?.message || err));
        throw new HttpsError('unavailable', 'Could not remove private document object from storage.');
      }
    }

    await docRef.delete();

    await writeActivityLog({
      source: 'document_storage',
      actorUid: callerUid,
      actorRole: isAdmin ? 'admin' : 'user',
      action: 'deleteUserDocument',
      targetType: 'document',
      targetId: `${ownerUid}/${documentType}`,
      ownerUid,
    });

    return { ok: true, deleted: true, documentType };
  },
);

