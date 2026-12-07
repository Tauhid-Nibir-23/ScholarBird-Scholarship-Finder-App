import 'package:firebase_core/firebase_core.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MobileBootstrap {
  const MobileBootstrap._();

  static FirebaseOptions get firebaseOptions => FirebaseOptions(
        apiKey: FirebaseClientConfig.webApiKey,
        authDomain: FirebaseClientConfig.authDomain,
        projectId: FirebaseClientConfig.projectId,
        messagingSenderId: FirebaseClientConfig.messagingSenderId,
        appId: FirebaseClientConfig.appId,
      );

  static Future<ScholarBirdDependencies> initialize() async {
    await ScholarBirdAssets.init();
    await Future.wait<void>([
      () async {
        try {
          await Firebase.initializeApp(options: firebaseOptions);
        } catch (e) {
          if (!e.toString().contains('duplicate-app')) rethrow;
        }
      }(),
      () async {
        try {
          await Supabase.initialize(
            url: SupabaseConfig.url,
            anonKey: SupabaseConfig.anonKey,
          ).timeout(const Duration(seconds: 6));
        } catch (e) {
          AppLogger.error('MobileBootstrap', 'Supabase init fallback', e);
        }
      }(),
    ]);
    return ScholarBirdDependenciesFactory.create(
      config: AppConfig.fromEnvironment(AppPlatformTarget.mobile),
    );
  }
}
