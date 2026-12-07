/// Canonical role values stored on `users/{uid}.role`.
///
/// These constants describe the public-facing role of a user account. The
/// existing ScholarBird architecture already uses the values `'user'` for
/// the default student account and `'admin'` for administrator accounts.
/// The community-facing code already references `'moderator'`. This file
/// is the single place where these strings are defined so the rest of the
/// codebase can refer to them by name instead of by literal.
library;

/// Logical role of an authenticated user.
enum UserRole {
  /// Default account role — a student who can discover scholarships,
  /// apply, and use the rest of the public app surface.
  student,

  /// Moderator account — can post to community surfaces and (in a future
  /// phase) moderate content. Moderator accounts are not permitted to
  /// access the admin dashboard.
  moderator,

  /// Administrator account — the only role permitted to access the
  /// admin dashboard. Admin accounts are not created via public signup.
  admin,
}

/// String representation stored on `users/{uid}.role`. The values match
/// the existing Firestore data so legacy accounts keep working without
/// migration.
extension UserRoleValues on UserRole {
  /// The value written to / read from the `role` field on the user
  /// document.
  String get value {
    switch (this) {
      case UserRole.student:
        return 'user';
      case UserRole.moderator:
        return 'moderator';
      case UserRole.admin:
        return 'admin';
    }
  }

  /// Returns the canonical [UserRole] for a stored value, or `null` if
  /// the value is unknown / missing. Treats `'user'` and the legacy
  /// `null` / empty value as the default student role.
  static UserRole? fromValue(Object? raw) {
    if (raw == null) return null;
    final normalized = raw.toString().trim().toLowerCase();
    if (normalized.isEmpty) return null;
    switch (normalized) {
      case 'user':
      case 'student':
        return UserRole.student;
      case 'moderator':
        return UserRole.moderator;
      case 'admin':
        return UserRole.admin;
      default:
        return null;
    }
  }
}
