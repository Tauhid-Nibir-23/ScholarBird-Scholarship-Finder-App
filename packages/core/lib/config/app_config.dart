/// Core application configuration for ScholarBird across mobile, web, and desktop.

enum AppPlatformTarget {
  mobile('mobile'),
  web('web'),
  desktop('desktop');

  const AppPlatformTarget(this.id);
  final String id;
}

/// Deployment environment selected at compile time via `--dart-define=APP_ENV=...`.
enum AppEnvironment {
  development('development'),
  testing('testing'),
  production('production');

  const AppEnvironment(this.id);
  final String id;

  static AppEnvironment parse(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'prod':
      case 'production':
        return AppEnvironment.production;
      case 'test':
      case 'testing':
      case 'staging':
        return AppEnvironment.testing;
      default:
        return AppEnvironment.development;
    }
  }
}

class AppConfig {
  const AppConfig({
    required this.target,
    this.environment = AppEnvironment.development,
    this.appTitle = 'ScholarBird',
    this.tagline = 'Fly Towards Your Future',
    this.firebaseProjectId = defaultFirebaseProjectId,
    this.functionsRegion = defaultFunctionsRegion,
    this.geminiProxyUrl = '',
    this.geminiModel = '',
    this.enableDemoFeatures = true,
  });

  /// Builds environment-aware configuration from Flutter `--dart-define` flags.
  factory AppConfig.fromEnvironment(AppPlatformTarget target) {
    const rawEnv =
        String.fromEnvironment('APP_ENV', defaultValue: 'development');
    final env = AppEnvironment.parse(rawEnv);
    const projectId = String.fromEnvironment(
      'FIREBASE_PROJECT_ID',
      defaultValue: defaultFirebaseProjectId,
    );
    const region = String.fromEnvironment(
      'FUNCTIONS_REGION',
      defaultValue: defaultFunctionsRegion,
    );
    const proxyUrl = String.fromEnvironment('GEMINI_PROXY_URL');
    const modelOverride = String.fromEnvironment('GEMINI_MODEL');
    const demoOverride = bool.fromEnvironment(
      'ENABLE_DEMO_FEATURES',
      defaultValue: true,
    );
    return AppConfig(
      target: target,
      environment: env,
      firebaseProjectId:
          projectId.isEmpty ? defaultFirebaseProjectId : projectId,
      functionsRegion: region.isEmpty ? defaultFunctionsRegion : region,
      geminiProxyUrl: proxyUrl.trim(),
      geminiModel: modelOverride.trim(),
      enableDemoFeatures: env != AppEnvironment.production && demoOverride,
    );
  }

  static const String defaultFirebaseProjectId = 'scholarbird-6b7f3';
  static const String defaultFunctionsRegion = 'us-central1';

  final AppPlatformTarget target;
  final AppEnvironment environment;
  final String appTitle;
  final String tagline;
  final String firebaseProjectId;
  final String functionsRegion;
  final String geminiProxyUrl;
  final String geminiModel;
  final bool enableDemoFeatures;

  bool get isProduction => environment == AppEnvironment.production;
  bool get isTesting => environment == AppEnvironment.testing;
  bool get isDevelopment => environment == AppEnvironment.development;
}

/// Client-side Firebase public web options with `--dart-define` overrides so
/// development, testing, and production environments can target distinct projects.
class FirebaseClientConfig {
  const FirebaseClientConfig._();

  static const String _defaultWebApiKey =
      'AIzaSyDbeU6ISdtaVfF5mX4T-1P7QVS_zMhroto';
  static const String _defaultAuthDomain = 'scholarbird-6b7f3.firebaseapp.com';
  static const String _defaultProjectId = AppConfig.defaultFirebaseProjectId;
  static const String _defaultSenderId = '792116114321';
  static const String _defaultAppId =
      '1:792116114321:web:2254ad018525f4e4f9e030';

  static String get webApiKey {
    const v = String.fromEnvironment('FIREBASE_WEB_API_KEY');
    return v.isNotEmpty ? v : _defaultWebApiKey;
  }

  static String get authDomain {
    const v = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
    return v.isNotEmpty ? v : _defaultAuthDomain;
  }

  static String get projectId {
    const v = String.fromEnvironment('FIREBASE_PROJECT_ID');
    return v.isNotEmpty ? v : _defaultProjectId;
  }

  static String get messagingSenderId {
    const v = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
    return v.isNotEmpty ? v : _defaultSenderId;
  }

  static String get appId {
    const v = String.fromEnvironment('FIREBASE_APP_ID');
    return v.isNotEmpty ? v : _defaultAppId;
  }
}

/// Centralised Supabase configuration without bundling `.env` client assets.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static String get url => _envUrl.isNotEmpty ? _envUrl : _url;
  static String get anonKey => _envAnonKey.isNotEmpty ? _envAnonKey : _anonKey;

  static const String documentsBucket = 'documents';
  static const String profileImagesBucket = 'profile-images';
  static const String mentorImagesBucket = 'mentor-images';
  static const String scholarshipBannersBucket = 'scholarship-banners';
  static const String notificationImagesBucket = 'notification-images';
  static const String adminImagesBucket = 'admin-images';
  static const String referenceResourcesBucket = 'reference-resources';
  static const String journeyCoversBucket = 'journey-covers';

  static const String _url = 'https://unhqqupfesjhjzjioweg.supabase.co';
  static const String _anonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVuaHFxdXBmZXNqaGp6amlvd2VnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU4NjQ5NTUsImV4cCI6MjEwMTQ0MDk1NX0.va0_M7tUwYdiQfle6p7VpaDB50QTFCRemYsItEaEEtA';
}
