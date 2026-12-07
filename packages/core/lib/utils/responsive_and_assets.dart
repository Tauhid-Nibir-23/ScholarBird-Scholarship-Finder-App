import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Resolves asset keys cleanly across root tests (`assets/...`) and workspace
/// app packages (`apps/{mobile,web,desktop}` where Pub bundles shared root
/// assets under `../../assets/...`).
class ScholarBirdAssets {
  const ScholarBirdAssets._();

  static Set<String>? _manifestAssets;

  static Future<void> init({AssetBundle? bundle}) async {
    try {
      final manifest =
          await AssetManifest.loadFromAssetBundle(bundle ?? rootBundle);
      _manifestAssets = manifest.listAssets().toSet();
    } catch (_) {
      _manifestAssets = null;
    }
  }

  /// Resolves a canonical asset key such as `assets/images/Logo_ScholarBird.png`.
  static String path(String canonicalKey) {
    final assets = _manifestAssets;
    if (assets == null) return canonicalKey;
    if (assets.contains(canonicalKey)) return canonicalKey;
    final workspaceRelative = '../../$canonicalKey';
    if (assets.contains(workspaceRelative)) return workspaceRelative;
    return canonicalKey;
  }

  @visibleForTesting
  static void setManifestForTesting(Set<String>? keys) {
    _manifestAssets = keys;
  }
}

/// Shared responsive layout helpers for mobile, tablet/web, and desktop.
enum ViewportClass { compact, medium, expanded }

class ScholarBirdBreakpoints {
  const ScholarBirdBreakpoints._();

  static const double compactMax = 600;
  static const double mediumMax = 1024;
  static const double desktopNavRailMin = 840;
  static const double maxContentWidth = 1240;

  static ViewportClass ofWidth(double width) {
    if (width < compactMax) return ViewportClass.compact;
    if (width < mediumMax) return ViewportClass.medium;
    return ViewportClass.expanded;
  }

  static ViewportClass of(BuildContext context) =>
      ofWidth(MediaQuery.sizeOf(context).width);

  static bool isCompact(BuildContext context) =>
      of(context) == ViewportClass.compact;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktopNavRailMin;

  static int gridColumns(double width, {int maxColumns = 3}) {
    if (width >= 1120) return maxColumns;
    if (width >= 680) return maxColumns.clamp(1, 2);
    return 1;
  }
}

/// Lightweight structured logger safe in debug and release builds.
class AppLogger {
  const AppLogger._();

  static void info(String tag, String message) {
    if (kDebugMode) debugPrint('[$tag] $message');
  }

  static void error(String tag, String message, [Object? err]) {
    if (kDebugMode) {
      debugPrint('[$tag] ERROR: $message${err == null ? '' : ' ($err)'}');
    }
  }
}
