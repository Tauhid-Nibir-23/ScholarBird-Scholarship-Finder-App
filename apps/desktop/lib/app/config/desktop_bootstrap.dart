import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_data/scholarbird_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DesktopBootstrap {
  const DesktopBootstrap._();

  static FirebaseOptions get firebaseOptions => FirebaseOptions(
        apiKey: FirebaseClientConfig.webApiKey,
        authDomain: FirebaseClientConfig.authDomain,
        projectId: FirebaseClientConfig.projectId,
        messagingSenderId: FirebaseClientConfig.messagingSenderId,
        appId: FirebaseClientConfig.appId,
      );

  static Future<ScholarBirdDependencies> initialize() async {
    await ScholarBirdAssets.init();

    // Linux has no native FlutterFire C++ plugin, so Firebase Auth & Firestore
    // run through LinuxFirebaseRestAdapter inside ScholarBirdDependenciesFactory.
    final isLinux = !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;
    await Future.wait<void>([
      if (!isLinux)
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
          AppLogger.error('DesktopBootstrap', 'Supabase init fallback', e);
        }
      }(),
    ]);

    return ScholarBirdDependenciesFactory.create(
      config: AppConfig.fromEnvironment(AppPlatformTarget.desktop),
      webApiKey: FirebaseClientConfig.webApiKey,
    );
  }
}
