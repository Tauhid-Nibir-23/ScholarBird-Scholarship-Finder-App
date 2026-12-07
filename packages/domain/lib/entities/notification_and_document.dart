/// Pure Dart notification entity aligned with Firestore `notifications`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.status = 'sent',
    this.audienceType = 'all',
    this.audienceCountry = '',
    this.audienceUserId = '',
    this.actionUrl = '',
    this.sentAt,
    this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String status;
  final String audienceType;
  final String audienceCountry;
  final String audienceUserId;
  final String actionUrl;
  final DateTime? sentAt;
  final DateTime? createdAt;

  DateTime get sortDate =>
      sentAt ?? createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  bool matchesUser({
    required String uid,
    required String email,
    required bool isPremium,
    required String country,
  }) {
    if (status.trim().toLowerCase() != 'sent') return false;
    switch (audienceType.trim().toLowerCase()) {
      case 'premium':
        return isPremium;
      case 'free':
        return !isPremium;
      case 'country':
        return country.trim().toLowerCase() ==
            audienceCountry.trim().toLowerCase();
      case 'user':
        final target = audienceUserId.trim().toLowerCase();
        return target.isNotEmpty &&
            (target == uid.trim().toLowerCase() ||
                target == email.trim().toLowerCase());
      case 'all':
      default:
        return true;
    }
  }
}

/// Supported student private document slot identifiers.
enum UserDocumentSlot {
  passport('passport', 'Passport'),
  nationalId('nationalId', 'National ID'),
  cv('cv', 'CV / Resume'),
  sop('sop', 'Statement of Purpose (SOP)'),
  transcript('transcript', 'Academic Transcript'),
  degreeCertificate('degreeCertificate', 'Degree Certificate'),
  englishProficiency('englishProficiency', 'IELTS / TOEFL'),
  recommendationLetter('recommendationLetter', 'Recommendation Letter'),
  other('other', 'Other Documents');

  const UserDocumentSlot(this.id, this.label);
  final String id;
  final String label;
}

/// Pure Dart representation of a private document metadata record under
/// `users/{uid}/documents/{documentType}`.
class UserDocumentRecord {
  const UserDocumentRecord({
    required this.documentType,
    this.fileName = '',
    this.contentType = '',
    this.storageBucket = 'documents',
    this.storagePath = '',
    this.fileSizeBytes = 0,
    this.verificationStatus = '',
    this.uploadedAt,
  });

  final String documentType;
  final String fileName;
  final String contentType;
  final String storageBucket;
  final String storagePath;
  final int fileSizeBytes;
  final String verificationStatus;
  final DateTime? uploadedAt;

  bool get isUploaded =>
      fileName.trim().isNotEmpty || storagePath.trim().isNotEmpty;
}
