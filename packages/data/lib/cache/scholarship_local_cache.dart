import 'dart:convert';

import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef SharedPreferencesLoader = Future<SharedPreferences> Function();

/// Local memory + SharedPreferences cache for scholarship browsing and
/// bounded offline fallback across Mobile, Web, and Desktop.
class ScholarshipLocalCache {
  ScholarshipLocalCache({
    SharedPreferencesLoader? preferencesLoader,
    this.ttl = const Duration(minutes: 5),
    this.maxCachedItems = 200,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const String cacheDataKey = 'scholarbird_cached_scholarships_v1';
  static const String cacheTimestampKey =
      'scholarbird_cached_scholarships_ts_v1';

  final SharedPreferencesLoader _preferencesLoader;
  final Duration ttl;
  final int maxCachedItems;

  List<Scholarship>? _memoryItems;
  DateTime? _memoryCachedAt;

  bool get hasFreshMemoryCache {
    if (_memoryItems == null || _memoryCachedAt == null) return false;
    return DateTime.now().toUtc().difference(_memoryCachedAt!) < ttl;
  }

  List<Scholarship>? get memoryItems => _memoryItems == null
      ? null
      : List<Scholarship>.unmodifiable(_memoryItems!);

  DateTime? get cachedAt => _memoryCachedAt;

  Future<ScholarshipCacheSnapshot> read() async {
    if (_memoryItems != null && _memoryItems!.isNotEmpty) {
      return ScholarshipCacheSnapshot(
        items: List<Scholarship>.unmodifiable(_memoryItems!),
        cachedAt: _memoryCachedAt,
        isFresh: hasFreshMemoryCache,
      );
    }

    try {
      final prefs = await _preferencesLoader();
      final rawJson = prefs.getString(cacheDataKey);
      if (rawJson == null || rawJson.isEmpty) {
        return const ScholarshipCacheSnapshot.empty();
      }
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const ScholarshipCacheSnapshot.empty();

      final items = decoded
          .whereType<Map>()
          .map((m) => Scholarship.fromJson(Map<String, dynamic>.from(m)))
          .where((s) => s.id.isNotEmpty)
          .toList();
      final tsMs = prefs.getInt(cacheTimestampKey);
      final cachedAt = tsMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true);

      _memoryItems = items;
      _memoryCachedAt = cachedAt;

      final isFresh =
          cachedAt != null && DateTime.now().toUtc().difference(cachedAt) < ttl;
      return ScholarshipCacheSnapshot(
        items: List<Scholarship>.unmodifiable(items),
        cachedAt: cachedAt,
        isFresh: isFresh,
      );
    } catch (err) {
      AppLogger.error('ScholarshipLocalCache', 'Failed to read cache', err);
      return const ScholarshipCacheSnapshot.empty();
    }
  }

  Future<void> write(List<Scholarship> items) async {
    if (items.isEmpty) return;
    final bounded = items.take(maxCachedItems).toList();
    final now = DateTime.now().toUtc();
    _memoryItems = bounded;
    _memoryCachedAt = now;

    try {
      final prefs = await _preferencesLoader();
      final encoded = jsonEncode(bounded.map((s) => s.toJson()).toList());
      await prefs.setString(cacheDataKey, encoded);
      await prefs.setInt(cacheTimestampKey, now.millisecondsSinceEpoch);
    } catch (err) {
      AppLogger.error('ScholarshipLocalCache', 'Failed to persist cache', err);
    }
  }

  Future<void> clear() async {
    _memoryItems = null;
    _memoryCachedAt = null;
    try {
      final prefs = await _preferencesLoader();
      await prefs.remove(cacheDataKey);
      await prefs.remove(cacheTimestampKey);
    } catch (err) {
      AppLogger.error('ScholarshipLocalCache', 'Failed to clear cache', err);
    }
  }
}

class ScholarshipCacheSnapshot {
  const ScholarshipCacheSnapshot({
    required this.items,
    required this.cachedAt,
    required this.isFresh,
  });

  const ScholarshipCacheSnapshot.empty()
      : items = const <Scholarship>[],
        cachedAt = null,
        isFresh = false;

  final List<Scholarship> items;
  final DateTime? cachedAt;
  final bool isFresh;

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
}
