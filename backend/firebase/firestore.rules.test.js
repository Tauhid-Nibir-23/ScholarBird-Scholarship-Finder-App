/**
 * Firestore Security Rules Emulator Test Suite (`scholarbird-6b7f3`).
 *
 * Requires the Firebase Firestore Emulator (default port 8080) and
 * `@firebase/rules-unit-testing`:
 *   npm install --no-save @firebase/rules-unit-testing
 *   firebase emulators:exec --only firestore "node --test backend/firebase/firestore.rules.test.js"
 */
const fs = require('node:fs');
const path = require('node:path');
const { after, before, beforeEach, describe, it } = require('node:test');
const {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} = require('@firebase/rules-unit-testing');
const {
  collectionGroup,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  updateDoc,
  where,
} = require('firebase/firestore');

const PROJECT_ID = 'scholarbird-6b7f3';
const RULES_PATH = path.resolve(__dirname, 'firestore.rules');

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: fs.readFileSync(RULES_PATH, 'utf8'),
      host: process.env.FIRESTORE_EMULATOR_HOST?.split(':')[0] || '127.0.0.1',
      port: Number(process.env.FIRESTORE_EMULATOR_HOST?.split(':')[1] || 8080),
    },
  });
});

after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users', 'student1'), {
      role: 'user',
      isAdmin: false,
      isModerator: false,
      suspended: false,
      isBanned: false,
      subscriptionStatus: 'free',
      premium: false,
      freeApplicationsLeft: 3,
      displayName: 'Student One',
    });
    await setDoc(doc(db, 'users', 'proStudent'), {
      role: 'user',
      isAdmin: false,
      isModerator: false,
      suspended: false,
      isBanned: false,
      subscriptionStatus: 'premium',
      premium: true,
      displayName: 'Pro Student',
    });
    await setDoc(doc(db, 'users', 'student2'), {
      role: 'user',
      isAdmin: false,
      isModerator: false,
      suspended: false,
      isBanned: false,
      subscriptionStatus: 'free',
      premium: false,
      displayName: 'Student Two',
    });
    await setDoc(doc(db, 'users', 'suspendedStudent'), {
      role: 'user',
      isAdmin: false,
      isModerator: false,
      suspended: true,
      isBanned: false,
      subscriptionStatus: 'free',
      premium: false,
      displayName: 'Suspended Student',
    });
    await setDoc(doc(db, 'users', 'modActive'), {
      role: 'moderator',
      isAdmin: false,
      isModerator: true,
      suspended: false,
      isBanned: false,
    });
    await setDoc(doc(db, 'users', 'modSuspended'), {
      role: 'moderator',
      isAdmin: false,
      isModerator: true,
      suspended: true,
      isBanned: false,
    });
    await setDoc(doc(db, 'users', 'admin1'), {
      role: 'admin',
      isAdmin: true,
      isModerator: false,
      suspended: false,
      isBanned: false,
    });
    await setDoc(doc(db, 'scholarships', 'sch1'), {
      title: 'Global Fellowship',
      country: 'UK',
      degree: 'Masters',
      field: 'CS',
      deadline: '2026-12-31',
      funding: 'Full',
      description: 'Scholarship details',
      isHidden: false,
      applicationCount: 1,
    });
    await setDoc(doc(db, 'users', 'student1', 'documents', 'cv'), {
      fileName: 'cv.pdf',
      storagePath: 'users/student1/cv/1_cv.pdf',
      isPrivateStorage: true,
    });
    await setDoc(doc(db, 'users', 'student1', 'payments', 'pay1'), {
      amount: 9.99,
      currency: 'USD',
      status: 'paid',
    });
    await setDoc(doc(db, 'payment_transactions', 'tx1'), {
      transactionId: 'tx1',
      uid: 'student1',
      category: 'pro_membership',
      referenceId: 'pro_monthly',
      amount: 990,
      currency: 'BDT',
      status: 'processing',
    });
    await setDoc(doc(db, 'users', 'student1', 'paymentIdempotency', 'idem1'), {
      transactionId: 'tx1',
    });
    await setDoc(doc(db, 'applications', 'student1_sch1'), {
      applicationId: 'student1_sch1',
      userId: 'student1',
      scholarshipId: 'sch1',
      status: 'IN_PROGRESS',
    });
    await setDoc(doc(db, 'assistance_requests', 'req1'), {
      userId: 'student1',
      status: 'pending_payment',
      price: 49,
    });
    await setDoc(doc(db, 'community_channels', 'ch1'), {
      name: 'STEM',
      description: 'STEM applicants',
      createdBy: 'modActive',
      isHidden: false,
    });
    await setDoc(doc(db, 'community_channels', 'ch1', 'members', 'student1'), {
      uid: 'student1',
      channelId: 'ch1',
    });
  });
});

describe('Firestore security rules', () => {
  it('denies unauthenticated access across collections', async () => {
    const anonDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(anonDb, 'scholarships', 'sch1')));
    await assertFails(getDoc(doc(anonDb, 'users', 'student1')));
    await assertFails(getDoc(doc(anonDb, 'applications', 'student1_sch1')));
  });

  it('prevents privilege, premium, ban, and quota escalation on users', async () => {
    const s1Db = testEnv.authenticatedContext('student1').firestore();
    await assertSucceeds(getDoc(doc(s1Db, 'users', 'student1')));
    await assertSucceeds(updateDoc(doc(s1Db, 'users', 'student1'), { displayName: 'Updated' }));

    await assertFails(updateDoc(doc(s1Db, 'users', 'student1'), { role: 'admin' }));
    await assertFails(updateDoc(doc(s1Db, 'users', 'student1'), { isModerator: true }));
    await assertFails(updateDoc(doc(s1Db, 'users', 'student1'), { subscriptionStatus: 'premium', premium: true }));
    await assertFails(updateDoc(doc(s1Db, 'users', 'student1'), { freeApplicationsLeft: 99 }));
    await assertFails(updateDoc(doc(s1Db, 'users', 'student1'), { isBanned: true }));
    await assertFails(updateDoc(doc(s1Db, 'users', 'student1'), { suspended: true }));
    await assertFails(updateDoc(doc(s1Db, 'users', 'student1'), { lastPaymentId: 'forged_pay', paymentGateway: 'manual' }));

    // Suspended users cannot mutate even safe profile fields or lift suspension.
    const suspendedDb = testEnv.authenticatedContext('suspendedStudent').firestore();
    await assertFails(updateDoc(doc(suspendedDb, 'users', 'suspendedStudent'), { suspended: false }));
    await assertFails(updateDoc(doc(suspendedDb, 'users', 'suspendedStudent'), { displayName: 'Should Fail' }));

    // Self-registration cannot claim elevated role or premium fields.
    const newcomerDb = testEnv.authenticatedContext('newUser').firestore();
    await assertSucceeds(
      setDoc(doc(newcomerDb, 'users', 'newUser'), {
        role: 'user',
        subscriptionStatus: 'free',
        freeApplicationsLeft: 3,
      }),
    );
    await assertFails(
      setDoc(doc(newcomerDb, 'users', 'evilUser'), { role: 'user' }),
    );
    const evilDb = testEnv.authenticatedContext('evilUser').firestore();
    await assertFails(setDoc(doc(evilDb, 'users', 'evilUser'), { role: 'admin' }));
    await assertFails(setDoc(doc(evilDb, 'users', 'evilUser'), { premium: true }));
  });

  it('blocks cross-user private reads and client payment writes', async () => {
    const s2Db = testEnv.authenticatedContext('student2').firestore();
    await assertFails(getDoc(doc(s2Db, 'users', 'student1')));
    await assertFails(getDoc(doc(s2Db, 'users', 'student1', 'documents', 'cv')));
    await assertFails(getDoc(doc(s2Db, 'users', 'student1', 'payments', 'pay1')));
    await assertFails(getDoc(doc(s2Db, 'applications', 'student1_sch1')));

    const s1Db = testEnv.authenticatedContext('student1').firestore();
    await assertSucceeds(getDoc(doc(s1Db, 'users', 'student1', 'payments', 'pay1')));
    await assertSucceeds(getDoc(doc(s1Db, 'payment_transactions', 'tx1')));
    await assertFails(getDoc(doc(s2Db, 'payment_transactions', 'tx1')));
    await assertFails(
      setDoc(doc(s1Db, 'payment_transactions', 'txSpoof'), {
        uid: 'student1',
        status: 'paid',
        amount: 0,
      }),
    );
    await assertFails(
      setDoc(doc(s1Db, 'users', 'student1', 'paymentIdempotency', 'idemSpoof'), {
        transactionId: 'tx1',
      }),
    );
    await assertFails(
      updateDoc(doc(s1Db, 'users', 'student1', 'payments', 'pay1'), { amount: 0 }),
    );
    await assertFails(
      setDoc(doc(s1Db, 'users', 'student1', 'payments', 'fakePay'), {
        status: 'paid',
        amount: 0,
      }),
    );
    // Owner can manage own private document metadata without verification fields,
    // while cross-user document mutation & self-verification are denied.
    await assertSucceeds(
      setDoc(doc(s1Db, 'users', 'student1', 'documents', 'sop'), {
        fileName: 'sop.pdf',
        storagePath: 'users/student1/sop/2_sop.pdf',
        isPrivateStorage: true,
      }),
    );
    await assertFails(
      setDoc(doc(s2Db, 'users', 'student1', 'documents', 'tamper'), {
        fileName: 'tamper.pdf',
      }),
    );
    await assertFails(
      updateDoc(doc(s1Db, 'users', 'student1', 'documents', 'cv'), {
        verificationStatus: 'verified',
      }),
    );
  });

  it('enforces moderator boundaries and suspends inactive moderators immediately', async () => {
    const modDb = testEnv.authenticatedContext('modActive').firestore();
    await assertSucceeds(getDoc(doc(modDb, 'users', 'student1')));
    await assertSucceeds(
      updateDoc(doc(modDb, 'scholarships', 'sch1'), {
        isFlagged: true,
        moderationNote: 'Check deadline',
      }),
    );
    // Moderators cannot change user roles/subscriptions or verify scholarship admin fields.
    await assertFails(updateDoc(doc(modDb, 'users', 'student1'), { role: 'moderator' }));
    await assertFails(updateDoc(doc(modDb, 'scholarships', 'sch1'), { adminVerified: true }));

    // Suspended moderator loses privileged read & moderation rights.
    const suspendedModDb = testEnv.authenticatedContext('modSuspended').firestore();
    await assertFails(getDoc(doc(suspendedModDb, 'users', 'student1')));
    await assertFails(
      updateDoc(doc(suspendedModDb, 'scholarships', 'sch1'), { isFlagged: true }),
    );
  });

  it('allows admin governance while blocking client writes to server-only collections', async () => {
    const adminDb = testEnv.authenticatedContext('admin1').firestore();
    const s1Db = testEnv.authenticatedContext('student1').firestore();
    await assertSucceeds(updateDoc(doc(adminDb, 'users', 'student1'), { role: 'moderator' }));
    await assertSucceeds(getDocs(collectionGroup(adminDb, 'payments')));
    await assertFails(
      setDoc(doc(adminDb, 'activity_logs', 'log1'), { action: 'manual_spoof' }),
    );
    await assertFails(deleteDoc(doc(s1Db, 'scholarships', 'sch1')));
    await assertSucceeds(deleteDoc(doc(adminDb, 'scholarships', 'sch1')));
  });

  it('gates community posts for Pro users and isolates channel membership queries', async () => {
    const freeDb = testEnv.authenticatedContext('student1').firestore();
    const proDb = testEnv.authenticatedContext('proStudent').firestore();

    await assertFails(
      setDoc(doc(freeDb, 'community_posts', 'postFree'), {
        createdBy: 'student1',
        authorName: 'Student One',
        authorRole: 'student',
        title: 'Hello',
        content: 'Blocked for free users',
        likes: 0,
        comments: 0,
        status: 'pending',
      }),
    );

    await assertSucceeds(
      setDoc(doc(proDb, 'community_posts', 'postPro'), {
        createdBy: 'proStudent',
        authorName: 'Pro Student',
        authorRole: 'student',
        title: 'SOP Tips',
        content: 'Draft early and ask mentors.',
        likes: 0,
        comments: 0,
        status: 'pending',
      }),
    );

    // Comment authorRole cannot be spoofed as admin by a student.
    await assertFails(
      setDoc(doc(proDb, 'community_posts', 'postPro', 'comments', 'cSpoof'), {
        createdBy: 'proStudent',
        authorName: 'Pro Student',
        authorRole: 'admin',
        content: 'Official admin note',
      }),
    );
    await assertSucceeds(
      setDoc(doc(proDb, 'community_posts', 'postPro', 'comments', 'cValid'), {
        createdBy: 'proStudent',
        authorName: 'Pro Student',
        authorRole: 'student',
        content: 'Start two months early!',
      }),
    );

    // Collection-group membership query works for owner and fails for other user's uid.
    await assertSucceeds(
      getDocs(query(collectionGroup(freeDb, 'members'), where('uid', '==', 'student1'))),
    );
    const s2Db = testEnv.authenticatedContext('student2').firestore();
    await assertFails(
      getDocs(query(collectionGroup(s2Db, 'members'), where('uid', '==', 'student1'))),
    );
  });

  it('protects monetization bookings and assistance request state transitions', async () => {
    const s1Db = testEnv.authenticatedContext('student1').firestore();
    await assertFails(
      setDoc(doc(s1Db, 'assistance_requests', 'reqEvil'), {
        userId: 'student1',
        status: 'paid',
        price: 0,
      }),
    );
    await assertFails(
      updateDoc(doc(s1Db, 'assistance_requests', 'req1'), { status: 'paid' }),
    );
    await assertSucceeds(
      updateDoc(doc(s1Db, 'assistance_requests', 'req1'), { status: 'cancelled' }),
    );

    await assertSucceeds(
      setDoc(doc(s1Db, 'mentor_bookings', 'bk1'), {
        userId: 'student1',
        mentorId: 'mentor1',
        status: 'pending_payment',
        price: 50,
        commissionRate: 0.2,
        platformFee: 10,
        mentorPayout: 40,
      }),
    );
    await assertFails(
      setDoc(doc(s1Db, 'mentor_bookings', 'bkEvil'), {
        userId: 'student1',
        mentorId: 'mentor1',
        status: 'confirmed',
        price: 50,
        commissionRate: 0.2,
        platformFee: 10,
        mentorPayout: 40,
      }),
    );
  });

  it('enforces student application ownership while locking reviewer/decision fields', async () => {
    const s1Db = testEnv.authenticatedContext('student1').firestore();
    const s2Db = testEnv.authenticatedContext('student2').firestore();

    await assertSucceeds(
      setDoc(doc(s1Db, 'applications', 'student1_sch2'), {
        applicationId: 'student1_sch2',
        userId: 'student1',
        scholarshipId: 'sch1',
        status: 'IN_PROGRESS',
      }),
    );
    await assertSucceeds(
      updateDoc(doc(s1Db, 'applications', 'student1_sch1'), {
        status: 'SUBMITTED',
        notes: 'Submitted online',
      }),
    );
    await assertFails(
      updateDoc(doc(s1Db, 'applications', 'student1_sch1'), {
        status: 'accepted',
      }),
    );
    await assertFails(
      updateDoc(doc(s1Db, 'applications', 'student1_sch1'), {
        reviewerNotes: 'Self-approved',
      }),
    );
    await assertFails(
      updateDoc(doc(s2Db, 'applications', 'student1_sch1'), {
        notes: 'Cross-user overwrite',
      }),
    );
  });
});
