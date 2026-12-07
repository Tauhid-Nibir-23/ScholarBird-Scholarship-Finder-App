/// Admin-side `applications` stream with permission-aware fallbacks.
///
/// The admin Applications / Analytics pages need to see every scholarship
/// application that has been submitted across ScholarBird. Historically
/// the application service writes each application to two places when a
/// student submits it:
///
///   * the top-level review queue at `/applications/{id}`, and
///   * a per-user mirror at `/users/{uid}/applications/{id}`.
///
/// Both write paths are still active for newly-submitted applications, but
/// **legacy applications that pre-date the top-level mirror only exist in
/// the per-user mirror**. Reading the top-level collection alone therefore
/// returns an empty list for any legacy dataset.
///
/// The naive approach — `firestore.collectionGroup('applications')` —
/// also fails on this app: the per-user read rule evaluates `isAdmin()`
/// inside the `match /users/{uid}/applications/{id}` block, which itself
/// performs a recursive `get()` on `users/{auth.uid}` to resolve the
/// admin's role. The Firestore rules engine rejects that combination
/// with `[cloud_firestore/permission-denied] Missing or insufficient
/// permissions` for collectionGroup queries, because the rules engine
/// cannot perform a `get()` on a *different* document while evaluating a
/// collectionGroup read. A previous iteration's fallback tried to read
/// the admin's own `/users/{auth.uid}/applications` subcollection, which
/// is empty for a separate admin account — producing the same empty
/// state that the user reported.
///
/// This helper instead reads from three sources that the admin can
/// legitimately access without invoking the collectionGroup / recursive-
/// `get()` rule path:
///
///   1. The top-level `/applications` collection (canonical review queue).
///   2. The `/users` collection, then per-user
///      `/users/{uid}/applications` subcollections (covers legacy mirror
///      data and doubles as a cross-check for current data).
///
/// Results are merged and deduplicated by document id. The top-level
/// document wins when the same id appears in both stores — the top-level
/// doc carries the full review-queue fields (`applicationId`,
/// `scholarshipTitle`, `documentsSnapshot`, `progress`, …) while the
/// per-user mirror only ever holds a subset. Either source may
/// permission-denied independently; the helper degrades gracefully and
/// still emits whatever data is readable.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// A deduplicated list of application documents ready for the admin
/// pages to render.
class AdminApplicationsSnapshot {
  const AdminApplicationsSnapshot(this.docs, {this.usedFallback = false});

  /// Documents that the admin can see — merged from the top-level
  /// `/applications` collection and every per-user mirror.
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;

  /// `true` when at least one of the underlying listeners errored and the
  /// helper had to fall back to a partial read. Useful for surfacing a
  /// soft notice in the UI.
  final bool usedFallback;
}

/// Returns a deduplicated stream of application documents for the admin
/// panel. See this file's library comment for the merge strategy.
Stream<AdminApplicationsSnapshot> adminApplicationsStream({
  FirebaseFirestore? firestore,
}) {
  final db = firestore ?? FirebaseFirestore.instance;

  late StreamController<AdminApplicationsSnapshot> controller;
  final merged = _MergedApplicationsBuffer(
    onEmit: (docs, usedFallback) =>
        controller.add(AdminApplicationsSnapshot(docs, usedFallback: usedFallback)),
  );
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? topSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? usersSub;
  final perUserSubs =
      <String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>{};
  final knownUserIds = <String>{};
  var cancelled = false;

  void cancelAll() {
    if (cancelled) return;
    cancelled = true;
    topSub?.cancel();
    usersSub?.cancel();
    for (final sub in perUserSubs.values) {
      sub.cancel();
    }
    perUserSubs.clear();
  }

  void attachPerUserSub(String uid) {
    if (cancelled || perUserSubs.containsKey(uid)) return;
    final sub = db
        .collection('users')
        .doc(uid)
        .collection('applications')
        .snapshots()
        .listen(
      (event) {
        merged.updateMirror(uid, event.docs);
      },
      onError: (error, stackTrace) {
        if (_isPermissionDenied(error)) {
          merged.markSourceFailed('mirror:$uid');
        } else {
          controller.addError(error, stackTrace);
        }
      },
      cancelOnError: false,
    );
    perUserSubs[uid] = sub;
  }

  void handleUsersSnapshot(QuerySnapshot<Map<String, dynamic>> users) {
    final uids = <String>{};
    for (final userDoc in users.docs) {
      uids.add(userDoc.id);
    }
    // Subscribe to per-user application subcollections for any new uid.
    for (final uid in uids) {
      if (!knownUserIds.contains(uid)) {
        knownUserIds.add(uid);
        attachPerUserSub(uid);
      }
    }
    // Drop per-user subs for uids that have been removed from /users.
    final stale = perUserSubs.keys.where((uid) => !uids.contains(uid)).toList();
    for (final uid in stale) {
      perUserSubs.remove(uid)?.cancel();
      knownUserIds.remove(uid);
      merged.dropMirror(uid);
    }
  }

  void attachListeners() {
    if (cancelled) return;

    // Source 1: top-level /applications — canonical review queue.
    topSub = db.collection('applications').snapshots().listen(
      (event) {
        merged.updateTopLevel(event.docs);
      },
      onError: (error, stackTrace) {
        if (_isPermissionDenied(error)) {
          merged.markSourceFailed('topLevel');
        } else {
          controller.addError(error, stackTrace);
        }
      },
      cancelOnError: false,
    );

    // Source 2: walk every /users/{uid}/applications subcollection.
    // This is the only way to surface legacy mirror-only data without
    // hitting the collectionGroup + recursive-get() rule conflict.
    usersSub = db.collection('users').snapshots().listen(
      handleUsersSnapshot,
      onError: (error, stackTrace) {
        if (_isPermissionDenied(error)) {
          merged.markSourceFailed('users');
        } else {
          controller.addError(error, stackTrace);
        }
      },
      cancelOnError: false,
    );
  }

  controller = StreamController<AdminApplicationsSnapshot>(
    onListen: attachListeners,
    onCancel: cancelAll,
  );

  return controller.stream;
}

bool _isPermissionDenied(Object error) {
  if (error is FirebaseException) {
    return error.code == 'permission-denied';
  }
  final text = error.toString().toLowerCase();
  return text.contains('permission-denied') ||
      text.contains('missing or insufficient permissions');
}

/// Internal merge state for [adminApplicationsStream].
///
/// Holds the latest snapshot from the top-level `/applications`
/// collection and one snapshot per `/users/{uid}/applications` mirror,
/// then exposes a merged view. Mirror docs are scoped by their parent
/// uid so two different applicants with a same-named application doc
/// (e.g. both wrote `applications/ErasMus001` in their per-user
/// subcollection) do not collide. Top-level docs are the canonical
/// review queue and still win over the per-user mirror for the same
/// logical application — matched by the top-level document's own id
/// (which the writer pins via `_applicationId(uid, scholarshipId)`).
class _MergedApplicationsBuffer {
  _MergedApplicationsBuffer({required this.onEmit});

  final void Function(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    bool usedFallback,
  ) onEmit;

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _topLevel = const [];
  final Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>> _mirrors =
      <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
  final Set<String> _failedSources = <String>{};

  bool _dirty = true;
  List<QueryDocumentSnapshot<Map<String, dynamic>>>? _lastEmitted;

  void updateTopLevel(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    _topLevel = docs;
    _failedSources.remove('topLevel');
    _scheduleEmit();
  }

  void updateMirror(
    String uid,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    if (docs.isEmpty) {
      _mirrors.remove(uid);
    } else {
      _mirrors[uid] = docs;
    }
    _failedSources.remove('mirror:$uid');
    _scheduleEmit();
  }

  void dropMirror(String uid) {
    if (_mirrors.remove(uid) != null) {
      _scheduleEmit();
    }
  }

  void markSourceFailed(String source) {
    if (_failedSources.add(source)) {
      _scheduleEmit();
    }
  }

  void _scheduleEmit() {
    if (!_dirty) return;
    _dirty = false;
    scheduleMicrotask(() {
      _dirty = true;
      final merged = _buildMerged();
      // Skip the emission when the merged docs are identical to the
      // previous emission so consumers don't rebuild on every tick.
      if (_lastEmitted != null && _sameDocs(_lastEmitted!, merged)) {
        return;
      }
      _lastEmitted = merged;
      onEmit(merged, _failedSources.isNotEmpty);
    });
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _buildMerged() {
    // Mirror docs are scoped per-parent so two applicants that each
    // happened to write a same-named doc (e.g. `ErasMus001`) are not
    // collapsed into one row. The merge key is `(uid, docId)`.
    final merged = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    final seenMirrorKeys = <String>{};
    for (final entry in _mirrors.entries) {
      final uid = entry.key;
      for (final doc in entry.value) {
        final key = '$uid|${doc.id}';
        if (seenMirrorKeys.add(key)) {
          merged.add(doc);
        }
      }
    }

    // Top-level docs win on collisions with mirror docs that share
    // their id. The application writer pins the top-level id to
    // `_applicationId(userId, scholarshipId)`, so a single top-level
    // doc maps to exactly one (uid, scholarship) pair and replaces
    // the matching mirror without losing unrelated mirror rows.
    final topLevelIds = <String>{};
    for (final doc in _topLevel) {
      topLevelIds.add(doc.id);
      merged.removeWhere((d) =>
          d.reference.path.startsWith('users/') && d.id == doc.id);
      merged.add(doc);
    }

    // Drop any mirror rows whose id was also written top-level so we
    // don't show the same logical application twice. (The loop above
    // already removes them when the top-level doc is iterated; this is
    // a no-op safety net for races where _topLevel hasn't arrived yet.)
    if (topLevelIds.isNotEmpty) {
      merged.removeWhere((d) =>
          d.reference.path.startsWith('users/') && topLevelIds.contains(d.id));
    }

    merged.sort((a, b) {
      final aTs = _timestampOf(a);
      final bTs = _timestampOf(b);
      return bTs.compareTo(aTs);
    });
    return merged;
  }

  static int _timestampOf(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    for (final field in const [
      'lastUpdated',
      'updatedAt',
      'appliedDate',
      'appliedAt',
      'submittedAt',
      'createdAt',
    ]) {
      final value = data[field];
      if (value is Timestamp) {
        return value.millisecondsSinceEpoch;
      }
    }
    return 0;
  }

  static bool _sameDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> a,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      // Compare full document paths: two mirror docs under different
      // users can share the same id (e.g. `ErasMus001`) but must not
      // be treated as identical.
      if (a[i].reference.path != b[i].reference.path) return false;
    }
    return true;
  }
}
