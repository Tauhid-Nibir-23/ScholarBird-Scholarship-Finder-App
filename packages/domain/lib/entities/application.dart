/// Pure domain entities and canonical normalization helpers for applications
/// and user documents.

enum ApplicationStatus {
  inProgress('in_progress', 'In Progress'),
  pending('pending', 'Pending'),
  submitted('submitted', 'Submitted'),
  underReview('under_review', 'Under Review'),
  accepted('accepted', 'Accepted'),
  rejected('rejected', 'Rejected'),
  withdrawn('withdrawn', 'Withdrawn');

  const ApplicationStatus(this.value, this.label);

  final String value;
  final String label;

  /// Canonical status parser aligning `'approved'` / `'awarded'` -> [accepted].
  static ApplicationStatus fromRaw(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'accepted':
      case 'approved':
      case 'awarded':
        return ApplicationStatus.accepted;
      case 'rejected':
      case 'declined':
        return ApplicationStatus.rejected;
      case 'under_review':
      case 'under review':
      case 'reviewing':
      case 'waiting':
      case 'waitlisted':
      case 'waiting_list':
      case 'waiting list':
      case 'on_hold':
        return ApplicationStatus.underReview;
      case 'submitted':
      case 'applied':
        return ApplicationStatus.submitted;
      case 'in_progress':
      case 'in progress':
        return ApplicationStatus.inProgress;
      case 'withdrawn':
        return ApplicationStatus.withdrawn;
      case 'pending':
      default:
        return ApplicationStatus.pending;
    }
  }

  static bool isApprovedLike(String? raw) =>
      fromRaw(raw) == ApplicationStatus.accepted;

  /// Resolves application timestamp consistently across `appliedAt`,
  /// `appliedDate`, `submittedAt`, and `createdAt`.
  static Object? pickAppliedTimestamp(Map<String, dynamic> data) =>
      data['appliedAt'] ??
      data['appliedDate'] ??
      data['submittedAt'] ??
      data['createdAt'];
}

class ScholarshipApplication {
  const ScholarshipApplication({
    required this.id,
    required this.userId,
    required this.scholarshipId,
    required this.scholarshipTitle,
    this.country = '',
    this.degree = '',
    this.university = '',
    this.imageUrl = '',
    this.applicantName = '',
    this.applicantEmail = '',
    this.applicantPhotoUrl = '',
    this.status = ApplicationStatus.pending,
    this.rawStatus = 'pending',
    this.appliedAt,
    this.currentStep = 0,
    this.checklist = const <String, bool>{},
    this.adminNotes = '',
    this.moderationNote = '',
    this.escalatedToAdmin = false,
    this.documentCount = 0,
  });

  final String id;
  final String userId;
  final String scholarshipId;
  final String scholarshipTitle;
  final String country;
  final String degree;
  final String university;
  final String imageUrl;
  final String applicantName;
  final String applicantEmail;
  final String applicantPhotoUrl;
  final ApplicationStatus status;
  final String rawStatus;
  final DateTime? appliedAt;
  final int currentStep;
  final Map<String, bool> checklist;
  final String adminNotes;
  final String moderationNote;
  final bool escalatedToAdmin;
  final int documentCount;
}

class UserDocument {
  const UserDocument({
    required this.id,
    required this.fileName,
    required this.downloadUrl,
    this.fileSizeBytes = 0,
    this.contentType = 'application/pdf',
    this.uploadedAt,
    this.verified = false,
    this.storagePath = '',
    this.storageBucket = 'documents',
    this.verificationStatus = 'pending',
    this.isPrivateStorage = true,
  });

  final String id;
  final String fileName;
  final String downloadUrl;
  final int fileSizeBytes;
  final String contentType;
  final DateTime? uploadedAt;
  final bool verified;
  final String storagePath;
  final String storageBucket;
  final String verificationStatus;
  final bool isPrivateStorage;
}
