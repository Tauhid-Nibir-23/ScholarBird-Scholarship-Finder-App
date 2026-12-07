/// Canonical user roles supported by ScholarBird.
///
/// Stored on `users/{uid}.role` in Firestore:
/// - `student`   -> `'user'` (canonical database string preserved for compatibility)
/// - `moderator` -> `'moderator'`
/// - `admin`     -> `'admin'`
enum UserRole {
  student('user', 'Student'),
  moderator('moderator', 'Moderator'),
  admin('admin', 'Admin');

  const UserRole(this.value, this.label);

  /// Exact Firestore `users/{uid}.role` string value.
  final String value;

  /// Human-readable display label.
  final String label;

  bool get isStaff => this == UserRole.admin || this == UserRole.moderator;

  /// Parses a raw role value with safe fallback to [UserRole.student].
  static UserRole fromString(String? raw, {bool isAdminFlag = false}) {
    if (isAdminFlag) return UserRole.admin;
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'admin':
      case 'superadmin':
        return UserRole.admin;
      case 'moderator':
      case 'mod':
        return UserRole.moderator;
      case 'user':
      case 'student':
      default:
        return UserRole.student;
    }
  }
}
