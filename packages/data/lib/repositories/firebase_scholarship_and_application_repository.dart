import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../cache/scholarship_local_cache.dart';
import '../datasources/linux_rest_backend.dart';
import '../mappers/firestore_mappers.dart';

class FirebaseScholarshipRepository
    implements
        ScholarshipRepository,
        PaginatedScholarshipRepository,
        ScholarshipBannerRepository {
  FirebaseScholarshipRepository({
    FirebaseFirestore? firestore,
    LinuxFirebaseRestAdapter? linuxAdapter,
    ScholarshipLocalCache? localCache,
    NetworkStatusMonitor? networkMonitor,
    SupabaseClient? supabase,
    this.liveQueryLimit = 200,
    this.cacheTtl = const Duration(minutes: 5),
  })  : _firestore = firestore,
        _linuxAdapter = linuxAdapter,
        _localCache = localCache ?? ScholarshipLocalCache(ttl: cacheTtl),
        _networkMonitor = networkMonitor ?? NetworkStatusMonitor.shared,
        _supabase = supabase;

  final FirebaseFirestore? _firestore;
  final LinuxFirebaseRestAdapter? _linuxAdapter;
  final ScholarshipLocalCache _localCache;
  final NetworkStatusMonitor _networkMonitor;
  final SupabaseClient? _supabase;
  final int liveQueryLimit;
  final Duration cacheTtl;

  SupabaseClient get _storage => _supabase ?? Supabase.instance.client;

  // Shared replaying streams avoid duplicate Firestore listeners when multiple
  // screens (Home, Discover, AI Advisor) subscribe to scholarships concurrently.
  final Map<bool, _SharedScholarshipStream> _sharedStreams = {};

  bool get _isLinux => !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<Scholarship>> watchScholarships({bool includeHidden = false}) {
    final shared = _sharedStreams.putIfAbsent(
      includeHidden,
      () => _SharedScholarshipStream(
        sourceFactory: () => _openRawScholarshipStream(includeHidden),
        localCache: includeHidden ? null : _localCache,
        networkMonitor: _networkMonitor,
      ),
    );
    return shared.stream;
  }

  Stream<List<Scholarship>> _openRawScholarshipStream(bool includeHidden) {
    if (_isLinux && _linuxAdapter != null) {
      return _linuxAdapter
          .watchCollection(kCollectionScholarships)
          .map((entries) {
        final items = entries
            .map((e) => FirestoreMappers.scholarshipFromMap(e.key, e.value))
            .where((s) => includeHidden || !s.isHidden)
            .toList();
        return items;
      });
    }

    Query<Map<String, dynamic>> query = _db.collection(kCollectionScholarships);
    if (!includeHidden) {
      query = query.where('isHidden', isEqualTo: false);
    }
    query = query.limit(includeHidden ? liveQueryLimit + 50 : liveQueryLimit);

    return query.snapshots().map(
          (snap) => snap.docs
              .map((d) => FirestoreMappers.scholarshipFromMap(d.id, d.data()))
              .where((s) => includeHidden || !s.isHidden)
              .toList(),
        );
  }

  @override
  Future<ScholarshipPage> fetchScholarshipsPage({
    int limit = 20,
    Object? cursor,
    bool includeHidden = false,
    String? country,
    String? degree,
    String? subject,
  }) async {
    final effectiveLimit = limit.clamp(1, 100);
    final hasCountry =
        country != null && country.isNotEmpty && country != 'All';
    final hasDegree = degree != null && degree.isNotEmpty && degree != 'All';
    final hasSubject =
        subject != null && subject.isNotEmpty && subject != 'All';
    final canCachePage = cursor == null &&
        !includeHidden &&
        !hasCountry &&
        !hasDegree &&
        !hasSubject;

    if (_isLinux && _linuxAdapter != null) {
      try {
        final offset = cursor is int ? cursor : 0;
        final entries = await _linuxAdapter
            .queryCollection(kCollectionScholarships, limit: 200)
            .timeout(const Duration(seconds: 20));
        final all = entries
            .map((e) => FirestoreMappers.scholarshipFromMap(e.key, e.value))
            .where((s) => includeHidden || !s.isHidden)
            .toList();
        _networkMonitor.markOnline();
        if (canCachePage && all.isNotEmpty) {
          unawaited(_localCache.write(all));
        }
        final filtered = const FilterScholarshipsUseCase()(
          scholarships: all,
          country: country ?? 'All',
          degree: degree ?? 'All',
          subject: subject ?? 'All',
        );
        final pageItems = filtered.skip(offset).take(effectiveLimit).toList();
        final nextOffset = offset + pageItems.length;
        return ScholarshipPage(
          items: pageItems,
          nextCursor: nextOffset < filtered.length ? nextOffset : null,
          hasMore: nextOffset < filtered.length,
        );
      } catch (err) {
        return _handlePageFailure(
          err,
          cursor: cursor,
          country: country,
          degree: degree,
          subject: subject,
        );
      }
    }

    try {
      Query<Map<String, dynamic>> query =
          _db.collection(kCollectionScholarships);
      if (!includeHidden) {
        query = query.where('isHidden', isEqualTo: false);
      }
      if (hasCountry) {
        query = query.where('country', isEqualTo: country);
      }
      query = query.orderBy('title');

      if (cursor is DocumentSnapshot<Map<String, dynamic>>) {
        query = query.startAfterDocument(cursor);
      }

      // Fetch one extra record only when no client-side degree/subject filter
      // requires additional scan headroom.
      final fetchSize = (hasDegree || hasSubject)
          ? (effectiveLimit * 3).clamp(effectiveLimit + 1, 150)
          : effectiveLimit + 1;
      final snap = await query
          .limit(fetchSize)
          .get(const GetOptions(source: Source.serverAndCache))
          .timeout(const Duration(seconds: 15));

      _networkMonitor.markOnline();
      final mapped = snap.docs
          .map((d) => FirestoreMappers.scholarshipFromMap(d.id, d.data()))
          .where((s) => includeHidden || !s.isHidden)
          .toList();

      if (canCachePage && mapped.isNotEmpty) {
        unawaited(_localCache.write(mapped));
      }

      final filtered = (hasDegree || hasSubject)
          ? const FilterScholarshipsUseCase()(
              scholarships: mapped,
              degree: degree ?? 'All',
              subject: subject ?? 'All',
            )
          : mapped;

      final hasMore =
          snap.docs.length >= fetchSize || filtered.length > effectiveLimit;
      final pageItems = filtered.take(effectiveLimit).toList();
      final DocumentSnapshot<Map<String, dynamic>>? nextCursorDoc =
          hasMore && snap.docs.isNotEmpty
              ? (pageItems.isEmpty
                  ? snap.docs.last
                  : snap.docs.lastWhere(
                      (d) => d.id == pageItems.last.id,
                      orElse: () => snap.docs.last,
                    ))
              : null;

      return ScholarshipPage(
        items: pageItems,
        nextCursor: nextCursorDoc,
        hasMore: hasMore,
      );
    } catch (err) {
      return _handlePageFailure(
        err,
        cursor: cursor,
        country: country,
        degree: degree,
        subject: subject,
      );
    }
  }

  Future<ScholarshipPage> _handlePageFailure(
    Object error, {
    required Object? cursor,
    String? country,
    String? degree,
    String? subject,
  }) async {
    _networkMonitor.markOffline(error);
    if (cursor == null) {
      final cached = await _localCache.read();
      if (cached.isNotEmpty) {
        final filtered = const FilterScholarshipsUseCase()(
          scholarships: cached.items,
          country: country ?? 'All',
          degree: degree ?? 'All',
          subject: subject ?? 'All',
        );
        return ScholarshipPage(
          items: filtered,
          nextCursor: null,
          hasMore: false,
          fromCache: true,
          cachedAt: cached.cachedAt,
        );
      }
    }
    throw error;
  }

  @override
  Future<List<Scholarship>> loadCachedScholarships() async {
    final snapshot = await _localCache.read();
    return snapshot.items;
  }

  @override
  Future<Scholarship?> getById(String scholarshipId) async {
    if (_isLinux && _linuxAdapter != null) {
      final data = await _linuxAdapter
          .getDocument('$kCollectionScholarships/$scholarshipId');
      return data == null
          ? null
          : FirestoreMappers.scholarshipFromMap(scholarshipId, data);
    }
    final doc =
        await _db.collection(kCollectionScholarships).doc(scholarshipId).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return FirestoreMappers.scholarshipFromMap(doc.id, data);
  }

  @override
  Stream<Set<String>> watchSavedIds(String uid) {
    return _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection('savedScholarships')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.id).toSet());
  }

  @override
  Future<void> toggleSaved(String uid, String scholarshipId) async {
    final ref = _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection('savedScholarships')
        .doc(scholarshipId);
    final doc = await ref.get();
    if (doc.exists) {
      await ref.delete();
    } else {
      await ref.set({'savedAt': FieldValue.serverTimestamp()});
    }
  }

  @override
  Future<String> createScholarship(Map<String, dynamic> data) async {
    final ref = await _db.collection(kCollectionScholarships).add({
      ...data,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<void> updateScholarship(
    String scholarshipId,
    Map<String, dynamic> data,
  ) async {
    await _db
        .collection(kCollectionScholarships)
        .doc(scholarshipId)
        .set(data, SetOptions(merge: true));
  }

  @override
  Future<void> deleteScholarship(String scholarshipId) async {
    await _db.collection(kCollectionScholarships).doc(scholarshipId).delete();
  }

  @override
  Future<String> uploadScholarshipBanner({
    required String fileName,
    required List<int> bytes,
    String contentType = 'image/jpeg',
  }) async {
    const maxBytes = 5 * 1024 * 1024;
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const ValidationFailure('Scholarship image must be under 5 MB.');
    }
    final sanitized = fileName
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final safeName = sanitized.isEmpty ? 'banner.jpg' : sanitized;
    final path = 'notices/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    try {
      await _storage.storage
          .from(SupabaseConfig.scholarshipBannersBucket)
          .uploadBinary(
            path,
            Uint8List.fromList(bytes),
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
      return _storage.storage
          .from(SupabaseConfig.scholarshipBannersBucket)
          .getPublicUrl(path);
    } catch (err) {
      throw AppException(
        'Could not upload image to scholarship-banners storage: $err',
      );
    }
  }
}

class FirebaseApplicationRepository
    implements ApplicationRepository, ModeratorApplicationReviewRepository {
  FirebaseApplicationRepository({
    required FunctionsGateway functionsGateway,
    FirebaseFirestore? firestore,
  })  : _functionsGateway = functionsGateway,
        _firestore = firestore;

  final FunctionsGateway _functionsGateway;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<ScholarshipApplication>> watchUserApplications(String uid) {
    return _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection(kCollectionApplications)
        .limit(100)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => FirestoreMappers.applicationFromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => (b.appliedAt ?? DateTime(1970))
            .compareTo(a.appliedAt ?? DateTime(1970)));
      return list;
    });
  }

  @override
  Stream<List<ScholarshipApplication>> watchAllApplications() {
    return _db
        .collectionGroup(kCollectionApplications)
        .limit(400)
        .snapshots()
        .map((snap) {
      // Applications exist in both `/applications/{id}` and mirrored
      // `/users/{uid}/applications/{id}`. Deduplicate by document ID while
      // preferring the top-level canonical review document when both exist.
      final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final doc in snap.docs) {
        final isTopLevel = doc.reference.parent.parent == null;
        final existing = byId[doc.id];
        if (existing == null || isTopLevel) {
          byId[doc.id] = doc;
        }
      }
      final list = byId.values
          .map((d) => FirestoreMappers.applicationFromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => (b.appliedAt ?? DateTime(1970))
            .compareTo(a.appliedAt ?? DateTime(1970)));
      return list;
    });
  }

  @override
  Future<Map<String, dynamic>> startTracking(String scholarshipId) {
    return _functionsGateway.call(
      'startScholarshipTracking',
      parameters: {'scholarshipId': scholarshipId},
    );
  }

  @override
  Future<void> updateChecklist(
    String uid,
    String applicationId,
    Map<String, bool> checklist,
  ) async {
    final batch = _db.batch();
    final userApp = _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection(kCollectionApplications)
        .doc(applicationId);
    final rootApp = _db.collection(kCollectionApplications).doc(applicationId);
    batch.set(userApp, {'checklist': checklist}, SetOptions(merge: true));
    batch.set(rootApp, {'checklist': checklist}, SetOptions(merge: true));
    await batch.commit();
  }

  @override
  Future<void> updateStatus(
    String uid,
    String applicationId,
    String status, {
    String? adminNotes,
  }) async {
    final normalized = ApplicationStatus.fromRaw(status).value;
    final payload = <String, dynamic>{
      'status': normalized,
      'updatedAt': FieldValue.serverTimestamp(),
      if (adminNotes != null) 'adminNotes': adminNotes,
    };
    final batch = _db.batch();
    batch.set(
      _db
          .collection(kCollectionUsers)
          .doc(uid)
          .collection(kCollectionApplications)
          .doc(applicationId),
      payload,
      SetOptions(merge: true),
    );
    final rootRef = _db.collection(kCollectionApplications).doc(applicationId);
    final rootSnap = await rootRef.get();
    if (rootSnap.exists) {
      batch.set(rootRef, payload, SetOptions(merge: true));
    }
    await batch.commit();
  }

  @override
  Future<bool> verifyApplication({
    required String applicationId,
    required String status,
    String? notes,
    String? applicantMessage,
  }) async {
    return submitModeratorReview(
      applicationId: applicationId,
      status: status,
      notes: notes,
      applicantMessage: applicantMessage,
    );
  }

  @override
  Stream<List<ScholarshipApplication>> watchModeratorReviewQueue() {
    return _db
        .collection(kCollectionApplications)
        .limit(250)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => FirestoreMappers.applicationFromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => (b.appliedAt ?? DateTime(1970))
            .compareTo(a.appliedAt ?? DateTime(1970)));
      return list;
    });
  }

  @override
  Future<bool> submitModeratorReview({
    required String applicationId,
    required String status,
    String? notes,
    String? moderationNote,
    bool escalatedToAdmin = false,
    String? escalationNote,
    String? applicantMessage,
  }) async {
    final res = await _functionsGateway.call(
      'verifyApplication',
      parameters: {
        'applicationId': applicationId,
        'status': status,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (moderationNote != null && moderationNote.isNotEmpty)
          'moderationNote': moderationNote,
        if (escalatedToAdmin) 'escalatedToAdmin': true,
        if (escalationNote != null && escalationNote.isNotEmpty)
          'escalationNote': escalationNote,
        if (applicantMessage != null && applicantMessage.isNotEmpty)
          'applicantMessage': applicantMessage,
      },
    );
    return res['ok'] == true;
  }
}

/// Ref-counted replaying broadcast stream backed by local cache so navigating
/// between Home, Discovery, and AI tabs reuses one live Firestore subscription.
class _SharedScholarshipStream {
  _SharedScholarshipStream({
    required Stream<List<Scholarship>> Function() sourceFactory,
    required ScholarshipLocalCache? localCache,
    required NetworkStatusMonitor networkMonitor,
  })  : _sourceFactory = sourceFactory,
        _localCache = localCache,
        _networkMonitor = networkMonitor;

  final Stream<List<Scholarship>> Function() _sourceFactory;
  final ScholarshipLocalCache? _localCache;
  final NetworkStatusMonitor _networkMonitor;

  StreamController<List<Scholarship>>? _controller;
  StreamSubscription<List<Scholarship>>? _upstream;
  List<Scholarship>? _latest;
  int _listeners = 0;

  Stream<List<Scholarship>> get stream {
    late final StreamController<List<Scholarship>> out;
    StreamSubscription<List<Scholarship>>? sub;
    out = StreamController<List<Scholarship>>(
      onListen: () {
        if (_latest != null) {
          out.add(_latest!);
        } else if (_localCache != null) {
          unawaited(_localCache.read().then((cached) {
            if (_latest == null && cached.isNotEmpty && !out.isClosed) {
              out.add(cached.items);
            }
          }));
        }
        _attach();
        sub = _controller!.stream.listen(
          (data) {
            if (!out.isClosed) out.add(data);
          },
          onError: (Object err, StackTrace st) {
            if (!out.isClosed) out.addError(err, st);
          },
        );
      },
      onCancel: () async {
        await sub?.cancel();
        _detach();
      },
    );
    return out.stream;
  }

  void _attach() {
    _listeners++;
    if (_controller != null && _upstream != null) return;
    _controller ??= StreamController<List<Scholarship>>.broadcast();
    _upstream = _sourceFactory().listen(
      (items) {
        _latest = items;
        _networkMonitor.markOnline();
        if (_localCache != null && items.isNotEmpty) {
          unawaited(_localCache.write(items));
        }
        if (_controller != null && !_controller!.isClosed) {
          _controller!.add(items);
        }
      },
      onError: (Object err, StackTrace st) async {
        _networkMonitor.markOffline(err);
        if (_latest == null && _localCache != null) {
          final cached = await _localCache.read();
          if (cached.isNotEmpty) {
            _latest = cached.items;
            if (_controller != null && !_controller!.isClosed) {
              _controller!.add(cached.items);
            }
            return;
          }
        }
        if (_controller != null && !_controller!.isClosed) {
          _controller!.addError(err, st);
        }
      },
    );
  }

  void _detach() {
    _listeners--;
    if (_listeners <= 0) {
      _listeners = 0;
      unawaited(_upstream?.cancel());
      _upstream = null;
    }
  }
}
