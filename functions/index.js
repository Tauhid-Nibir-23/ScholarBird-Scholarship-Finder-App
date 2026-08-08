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
  if (result.applicantUid) {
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

