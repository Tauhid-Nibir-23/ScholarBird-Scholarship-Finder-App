const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

initializeApp();
const db = getFirestore();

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
  const scholarshipId = String(request.data?.scholarshipId || '').trim();
  if (!scholarshipId) throw new HttpsError('invalid-argument', 'Scholarship id is required.');

  const uid = request.auth.uid;
  const userRef = db.collection('users').doc(uid);
  const scholarshipRef = db.collection('scholarships').doc(scholarshipId);
  const [userSnapshot, scholarshipSnapshot, documentsSnapshot] = await Promise.all([
    userRef.get(), scholarshipRef.get(), userRef.collection('documents').get(),
  ]);
  if (!scholarshipSnapshot.exists) throw new HttpsError('not-found', 'Scholarship not found.');
  const profile = userSnapshot.data() || {};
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
  const applicationId = String(request.data?.applicationId || '').trim();
  const action = String(request.data?.action || '').trim();
  if (!applicationId || !['submitted', 'checklist'].includes(action)) {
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
    const snapshot = await transaction.get(applicationRef);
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
  // Roles can come from custom claims or the users/{uid} document. Trust the
  // custom claim first because it can't be forged from the client. Suspended
  // moderators are denied — the role field is present but the user is
  // temporarily disabled, so they cannot take privileged actions.
  let role = token.role;
  let suspended = token.suspended === true;
  if (!role || token.suspended === undefined) {
    const snap = await db.collection('users').doc(uid).get();
    const data = snap.exists ? snap.data() : {};
    if (!role) role = String(data.role || '');
    if (token.suspended === undefined) suspended = data.suspended === true;
  }
  if (!['moderator', 'admin'].includes(role)) {
    throw new HttpsError(
      'permission-denied',
      'Moderator access is required for this action.',
    );
  }
  if (suspended) {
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
  const reportId = String(request.data?.reportId || '').trim();
  if (!reportId) {
    throw new HttpsError('invalid-argument', 'reportId is required.');
  }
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
      console.error('applyContentSideEffects failed', err);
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
  const reportId = String(request.data?.reportId || '').trim();
  if (!reportId) {
    throw new HttpsError('invalid-argument', 'reportId is required.');
  }
  const assigneeUid = request.data?.assigneeUid == null
    ? null
    : String(request.data.assigneeUid);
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
  const reportId = String(request.data?.reportId || '').trim();
  if (!reportId) {
    throw new HttpsError('invalid-argument', 'reportId is required.');
  }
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
  const applicationId = asString(request.data?.applicationId).trim();
  if (!applicationId) {
    throw new HttpsError('invalid-argument', 'applicationId is required.');
  }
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
  const scholarshipTitle = asString(request.data?.scholarshipTitle).trim();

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
  const userId = asString(request.data?.userId).trim();
  const documentId = asString(request.data?.documentId).trim();
  const status = asString(request.data?.status).trim();
  if (!userId || !documentId) {
    throw new HttpsError(
      'invalid-argument',
      'userId and documentId are required.',
    );
  }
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
  const userId = asString(request.data?.userId).trim();
  const targetRole = asString(request.data?.targetRole).trim();
  if (!userId) {
    throw new HttpsError('invalid-argument', 'userId is required.');
  }
  if (!USER_ROLES.has(targetRole)) {
    throw new HttpsError(
      'invalid-argument',
      `Unknown targetRole "${targetRole}".`,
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
  const userId = asString(request.data?.userId).trim();
  if (!userId) {
    throw new HttpsError('invalid-argument', 'userId is required.');
  }
  const reason = asString(request.data?.reason).slice(0, 1000);

  const userRef = db.collection('users').doc(userId);
  await db.runTransaction(async (tx) => {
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
  });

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
  const userId = asString(request.data?.userId).trim();
  if (!userId) {
    throw new HttpsError('invalid-argument', 'userId is required.');
  }

  const userRef = db.collection('users').doc(userId);
  await db.runTransaction(async (tx) => {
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

  const applicationsSnap = await db.collection('applications').get();
  const usersSnap = await db.collection('users').get();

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
  const refreshedTop = await db.collection('applications').get();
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
  const applicantUid = asString(request.data?.applicantUid).trim();
  const scholarshipId = asString(request.data?.scholarshipId).trim();
  if (!applicantUid) {
    throw new HttpsError('invalid-argument', 'applicantUid is required.');
  }
  if (!scholarshipId) {
    throw new HttpsError('invalid-argument', 'scholarshipId is required.');
  }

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
  if (!email) {
    throw new HttpsError(
      'failed-precondition',
      'No email is associated with this account.',
    );
  }
  const allowlist = readAdminEmailAllowlist();
  if (!allowlist.length || !allowlist.includes(email)) {
    throw new HttpsError(
      'permission-denied',
      'Your email is not in the admin allowlist. ' +
        'Set the ADMIN_EMAILS environment variable for this function ' +
        'and redeploy, or ask an existing admin to set your role manually.',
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
    await writeActivityLog({
      source: 'system',
      actorUid: uid,
      actorRole: 'admin',
      action: 'bootstrapAdminRole',
      targetType: 'user',
      targetId: uid,
      email,
    });
  }

  return { ok: true, role: 'admin', alreadyAdmin: before.alreadyAdmin === true };
});

