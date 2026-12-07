/// Priority assigned by the moderator or auto-classification.
///
/// Low/Medium are routine moderation work. High/Urgent are surfaced to the
/// top of the queue and trigger "Awaiting admin" referrals when the moderator
/// cannot resolve them alone.
library;

enum ReportPriority {
  low,
  medium,
  high,
  urgent;

  String get id {
    switch (this) {
      case ReportPriority.low:
        return 'low';
      case ReportPriority.medium:
        return 'medium';
      case ReportPriority.high:
        return 'high';
      case ReportPriority.urgent:
        return 'urgent';
    }
  }

  String get label {
    switch (this) {
      case ReportPriority.low:
        return 'Low';
      case ReportPriority.medium:
        return 'Medium';
      case ReportPriority.high:
        return 'High';
      case ReportPriority.urgent:
        return 'Urgent';
    }
  }

  /// Sort order, lower = earlier in queue. `urgent` first.
  int get sortWeight {
    switch (this) {
      case ReportPriority.urgent:
        return 0;
      case ReportPriority.high:
        return 1;
      case ReportPriority.medium:
        return 2;
      case ReportPriority.low:
        return 3;
    }
  }

  static ReportPriority fromId(String? value) {
    for (final p in ReportPriority.values) {
      if (p.id == value) return p;
    }
    return ReportPriority.medium;
  }
}