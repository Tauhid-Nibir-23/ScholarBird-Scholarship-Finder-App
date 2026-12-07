import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../mappers/firestore_mappers.dart';
import '../services/private_document_storage_service.dart';

class FirebaseNotificationRepository
    implements NotificationRepository, AdminNotificationComposerRepository {
  FirebaseNotificationRepository({FirebaseFirestore? firestore})
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<AppNotification>> watchNotifications() {
    return _db
        .collection(kCollectionNotifications)
        .limit(100)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map((doc) {
        final data = doc.data();
        final audience = data['audience'] is Map
            ? Map<String, dynamic>.from(data['audience'] as Map)
            : const <String, dynamic>{};
        final query = audience['query'] is Map
            ? Map<String, dynamic>.from(audience['query'] as Map)
            : const <String, dynamic>{};
        return AppNotification(
          id: doc.id,
          title: (data['title'] ?? '').toString(),
          body: (data['body'] ?? '').toString(),
          status: (data['status'] ?? '').toString(),
          audienceType: (audience['type'] ?? 'all').toString(),
          audienceCountry: (query['country'] ?? '').toString(),
          audienceUserId: (query['userId'] ?? '').toString(),
          actionUrl: (data['actionUrl'] ?? data['url'] ?? '').toString(),
          sentAt: FirestoreMappers.parseDate(data['sentAt']),
          createdAt: FirestoreMappers.parseDate(data['createdAt']),
        );
      }).toList()
        ..sort((a, b) => b.sortDate.compareTo(a.sortDate));
      return list;
    });
  }

  @override
  Stream<Set<String>> watchReadIds(String uid) {
    return _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection('notificationReads')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.id).toSet());
  }

  @override
  Future<void> markAsRead(String uid, String notificationId) async {
    await _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection('notificationReads')
        .doc(notificationId)
        .set(<String, dynamic>{
      'readAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<String> broadcastNotification({
    required String title,
    required String body,
    required String audienceType,
    String? audienceValue,
    String? actionUrl,
  }) async {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty || cleanBody.isEmpty) {
      throw const ValidationFailure(
          'Notification title and body are required.');
    }
    final normalizedType =
        audienceType.trim().isEmpty ? 'all' : audienceType.trim();
    final trimmedValue = (audienceValue ?? '').trim();
    final label = switch (normalizedType) {
      'premium' => 'Pro users',
      'free' => 'Free users',
      'country' => 'Country: $trimmedValue',
      'user' => 'User: $trimmedValue',
      _ => 'All users',
    };
    final query = <String, Object?>{
      if (normalizedType == 'premium') 'premium': true,
      if (normalizedType == 'free') 'premium': false,
      if (normalizedType == 'country' && trimmedValue.isNotEmpty)
        'country': trimmedValue,
      if (normalizedType == 'user' && trimmedValue.isNotEmpty)
        'userId': trimmedValue,
    };
    final ref = await _db.collection(kCollectionNotifications).add({
      'title': cleanTitle,
      'body': cleanBody,
      'audience': <String, Object?>{
        'type': normalizedType,
        'label': label,
        'query': query,
      },
      if (actionUrl != null && actionUrl.trim().isNotEmpty)
        'actionUrl': actionUrl.trim(),
      'status': 'sent',
      'type': 'admin_broadcast',
      'sentAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }
}

class FirebaseUserDocumentRepository implements UserDocumentRepository {
  FirebaseUserDocumentRepository({
    required FunctionsGateway functionsGateway,
    FirebaseFirestore? firestore,
    PrivateDocumentStorageService? storageService,
  })  : _firestore = firestore,
        _storage = storageService ??
            PrivateDocumentStorageService(functionsGateway: functionsGateway);

  final FirebaseFirestore? _firestore;
  final PrivateDocumentStorageService _storage;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<UserDocumentRecord>> watchDocuments(String uid) {
    return _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection('documents')
        .snapshots()
        .map((snap) {
      final byId = <String, UserDocumentRecord>{
        for (final doc in snap.docs) doc.id: _fromMap(doc.id, doc.data()),
      };
      return UserDocumentSlot.values
          .map((slot) =>
              byId[slot.id] ?? UserDocumentRecord(documentType: slot.id))
          .toList(growable: false);
    });
  }

  UserDocumentRecord _fromMap(String id, Map<String, dynamic> data) {
    return UserDocumentRecord(
      documentType: (data['documentType'] ?? id).toString(),
      fileName: (data['fileName'] ?? '').toString(),
      contentType: (data['contentType'] ?? '').toString(),
      storageBucket: (data['storageBucket'] ?? 'documents').toString(),
      storagePath: (data['storagePath'] ?? '').toString(),
      fileSizeBytes: FirestoreMappers.asInt(
        data['fileSizeBytes'] ?? data['fileSize'],
      ),
      verificationStatus: (data['verificationStatus'] ?? '').toString(),
      uploadedAt: FirestoreMappers.parseDate(data['uploadedAt']),
    );
  }

  @override
  Future<void> uploadDocument({
    required String documentType,
    required String fileName,
    required List<int> bytes,
    String? contentType,
  }) async {
    await _storage.uploadDocument(
      documentType: documentType,
      fileName: fileName,
      bytes: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      contentType: contentType,
    );
  }

  @override
  Future<String> getSignedDownloadUrl({required String documentType}) async {
    final result = await _storage.getSignedDownloadUrl(
      documentType: documentType,
    );
    return result.signedUrl;
  }

  @override
  Future<void> deleteDocument({required String documentType}) async {
    await _storage.deleteDocument(documentType: documentType);
  }
}
