/// Centralised Supabase configuration. Values can be overridden at build time
/// via `--dart-define=SUPABASE_URL=...` / `--dart-define=SUPABASE_ANON_KEY=...`,
/// with the ScholarBird project publishable fallbacks baked in so mobile, web,
/// and desktop builds work out of the box without bundling `.env` assets.
///
/// The legacy `anon` JWT (starts with `eyJhbGciOi...`) is used because
/// `supabase_flutter` predates full support for the new
/// `sb_publishable_...` format.
library;

/// Supabase project credentials and bucket names.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Project URL (e.g. `https://xyz.supabase.co`).
  static String get url => _envUrl.isNotEmpty ? _envUrl : _url;

  /// Legacy `anon` JWT used by the Flutter SDK.
  static String get anonKey => _envAnonKey.isNotEmpty ? _envAnonKey : _anonKey;

  /// Storage bucket that holds user-uploaded documents.
  static const String documentsBucket = 'documents';

  /// Storage bucket that holds user profile pictures (one per user:
  /// `profile-images/{uid}.jpg`).
  static const String profileImagesBucket = 'profile-images';

  /// Storage bucket that holds mentor profile pictures (one per mentor:
  /// `mentor-images/{mentorId}.jpg`).
  static const String mentorImagesBucket = 'mentor-images';

  /// Storage bucket that holds scholarship banner images (one per
  /// scholarship: `scholarship-banners/{scholarshipId}.jpg`).
  static const String scholarshipBannersBucket = 'scholarship-banners';

  /// Storage bucket that holds notification images for broadcasts.
  static const String notificationImagesBucket = 'notification-images';

  /// Storage bucket that holds admin profile pictures (one per admin:
  /// `admin-images/{uid}.jpg`).
  static const String adminImagesBucket = 'admin-images';

  /// Storage bucket that holds admin-published reference / sample
  /// documents (SOPs, CVs, guides, …) surfaced in the user-facing
  /// Reference Resources library. Object layout:
  /// `reference-resources/{resourceId}/{timestamp}-{fileName}`.
  static const String referenceResourcesBucket = 'reference-resources';

  /// Storage bucket that holds cover images for Scholarship Journey
  /// posts. Object layout:
  /// `journey-covers/{postId}-{timestamp}.jpg`. One cover per post;
  /// re-uploads overwrite the previous object.
  static const String journeyCoversBucket = 'journey-covers';

  // Hard-coded fallback credentials. The legacy `anon` JWT is what the
  // current Flutter SDK accepts. Replace if you rotate keys.
  static const String _url = 'https://unhqqupfesjhjzjioweg.supabase.co';
  static const String _anonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVuaHFxdXBmZXNqaGp6amlvd2VnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU4NjQ5NTUsImV4cCI6MjEwMTQ0MDk1NX0.va0_M7tUwYdiQfle6p7VpaDB50QTFCRemYsItEaEEtA';
}
