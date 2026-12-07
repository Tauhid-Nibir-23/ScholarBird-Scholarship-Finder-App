/// Lifecycle of a [ContentReport].
///
/// The state machine is:
///
///   open ──▶ in_review ──▶ awaiting_admin ──▶ resolved
///     │           │                              ▲
///     │           └──────────────────────────────┘
///     └────────▶ dismissed
library;

enum ReportStatus {
  open,
  inReview,
  awaitingAdmin,
  resolved,
  dismissed;

  /// Firestore-stored string form. Stable, do not rename without a migration.
  String get id {
    switch (this) {
      case ReportStatus.open:
        return 'open';
      case ReportStatus.inReview:
        return 'in_review';
      case ReportStatus.awaitingAdmin:
        return 'awaiting_admin';
      case ReportStatus.resolved:
        return 'resolved';
      case ReportStatus.dismissed:
        return 'dismissed';
    }
  }

  /// Human-readable label used in the moderator UI.
  String get label {
    switch (this) {
      case ReportStatus.open:
        return 'Open';
      case ReportStatus.inReview:
        return 'In review';
      case ReportStatus.awaitingAdmin:
        return 'Awaiting admin';
      case ReportStatus.resolved:
        return 'Resolved';
      case ReportStatus.dismissed:
        return 'Dismissed';
    }
  }

  /// Whether this state is treated as "still actionable" in queue counts.
  bool get isOpen =>
      this == ReportStatus.open ||
      this == ReportStatus.inReview ||
      this == ReportStatus.awaitingAdmin;

  static ReportStatus fromId(String? value) {
    for (final s in ReportStatus.values) {
      if (s.id == value) return s;
    }
    return ReportStatus.open;
  }
}