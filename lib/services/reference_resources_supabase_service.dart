/// Supabase-backed implementation of the reference-resources data layer.
///
/// Persists metadata in the `reference_resources` Postgres table and
/// stores the actual files in the `reference-resources` Supabase Storage
/// bucket. Reads are exposed as realtime streams so the user-side grid
/// and the admin Library both update live when rows change.
///
/// Replaces the Firestore-based [ReferenceResourcesService] entirely —
/// no Firebase dependency is required for this feature anymore.
library;

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/reference_resource_model.dart';

/// Coordinates Supabase reads/writes for reference resources.
class ReferenceResourcesSupabaseService {
  ReferenceResourcesSupabaseService._();

  /// Shared singleton instance.
  static final ReferenceResourcesSupabaseService instance =
      ReferenceResourcesSupabaseService._();

  static const String _table = 'reference_resources';
  static const String _bucket = 'reference-resources';

  SupabaseClient get _client => Supabase.instance.client;

  // ───────────────────────── Reads ─────────────────────────

  /// Streams the full list of resources, newest first.
  ///
  /// When [publishedOnly] is `true`, drafts are filtered out (default for
  /// the user-facing library). When [category] is provided, results are
  /// further narrowed to that category.
  Stream<List<ReferenceResourceModel>> streamResources({
    bool publishedOnly = true,
    ReferenceResourceCategory? category,
  }) {
    final query = _client.from(_table).stream(primaryKey: ['id']);
    // Supabase `stream()` does not allow post-hoc `.where()` chaining on
    // the realtime payload, so we filter inside `.map`.
    return query.map((rows) {
      final items = rows
          .map((m) => _rowToModel(m))
          .where((m) => !publishedOnly || m.isPublished)
          .where((m) => category == null || m.category == category)
          .toList()
        ..sort((a, b) {
          final at = a.updatedAt ?? a.publishedAt;
          final bt = b.updatedAt ?? b.publishedAt;
          if (at == null && bt == null) return 0;
          if (at == null) return 1;
          if (bt == null) return -1;
          return bt.compareTo(at);
        });
      return items;
    });
  }

  /// Streams a single resource by id; emits `null` if the row is missing.
  Stream<ReferenceResourceModel?> streamResource(String id) {
    return _client
        .from(_table)
        .stream(primaryKey: ['id'])
        .eq('id', id)
        .map((rows) => rows.isEmpty ? null : _rowToModel(rows.first));
  }

  // ───────────────────────── Writes ─────────────────────────

  /// Inserts or updates a resource. When [resource.id] is empty a new
  /// row is created and the freshly-minted id is returned.
  Future<String> saveResource(ReferenceResourceModel resource) async {
    if (resource.title.trim().isEmpty) {
      throw ArgumentError('Title is required.');
    }
    if (resource.fileUrl.trim().isEmpty) {
      throw ArgumentError('File URL is required.');
    }

    final now = DateTime.now().toUtc();
    final row = _modelToRow(
      resource,
      publishedAt: resource.publishedAt ?? (resource.isPublished ? now : null),
      updatedAt: now,
    );

    String id = resource.id;
    if (id.isEmpty) {
      final inserted = await _client
          .from(_table)
          .insert(row)
          .select('id')
          .single();
      id = inserted['id'] as String;
    } else {
      await _client.from(_table).upsert(<String, dynamic>{
        'id': id,
        ...row,
      });
    }
    return id;
  }

  /// Toggles the `is_published` flag for a resource.
  Future<void> setPublished(String id, bool published) async {
    await _client.from(_table).update(<String, dynamic>{
      'is_published': published,
      'published_at': published ? DateTime.now().toUtc().toIso8601String() : null,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  /// Atomically increments the download counter for [id].
  Future<void> incrementDownloadCount(String id) async {
    // Postgres RPC is the safe + cheap path here; falls back to a
    // read-modify-write update if the RPC isn't installed.
    try {
      await _client.rpc('increment_reference_downloads',
          params: <String, dynamic>{'row_id': id});
    } catch (_) {
      final current = await _client
          .from(_table)
          .select('download_count')
          .eq('id', id)
          .maybeSingle();
      final next = ((current?['download_count'] as num?)?.toInt() ?? 0) + 1;
      await _client
          .from(_table)
          .update(<String, dynamic>{'download_count': next})
          .eq('id', id);
    }
  }

  /// Deletes the resource with the given [id].
  Future<void> deleteResource(String id) async {
    await _client.from(_table).delete().eq('id', id);
  }

  // ───────────────────────── Mapping ─────────────────────────

  ReferenceResourceModel _rowToModel(Map<String, dynamic> row) {
    final tagsRaw = row['tags'];
    final tags = tagsRaw is List
        ? tagsRaw.whereType<String>().toList(growable: false)
        : const <String>[];

    return ReferenceResourceModel(
      id: (row['id'] ?? '').toString(),
      title: (row['title'] ?? '').toString(),
      description: (row['description'] ?? '').toString(),
      category: ReferenceResourceCategory.tryFromId(
            (row['category'] ?? '').toString(),
          ) ??
          ReferenceResourceCategory.fromLabel((row['category'] ?? '').toString()),
      fileUrl: (row['file_url'] ?? '').toString(),
      fileType: (row['file_type'] ?? 'pdf').toString(),
      thumbnailUrl: row['thumbnail_url'] as String?,
      authorName: row['author_name'] as String?,
      tags: tags,
      isPublished: row['is_published'] != false,
      downloadCount: (row['download_count'] as num?)?.toInt() ?? 0,
      publishedAt: _parseTimestamp(row['published_at']),
      updatedAt: _parseTimestamp(row['updated_at']),
    );
  }

  Map<String, dynamic> _modelToRow(
    ReferenceResourceModel m, {
    DateTime? publishedAt,
    DateTime? updatedAt,
  }) {
    return <String, dynamic>{
      'title': m.title.trim(),
      'description': m.description.trim(),
      'category': m.category.id,
      'file_url': m.fileUrl.trim(),
      'file_type': m.fileType.trim().isEmpty ? 'pdf' : m.fileType.trim(),
      'thumbnail_url': m.thumbnailUrl?.trim(),
      'author_name': m.authorName?.trim(),
      'tags': m.tags,
      'is_published': m.isPublished,
      'download_count': m.downloadCount,
      'published_at': publishedAt?.toUtc().toIso8601String(),
      'updated_at': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };
  }

  DateTime? _parseTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  /// The Supabase Storage bucket that holds the actual files. Exposed so
  /// the file-picker service can use the same constant.
  static String get bucketName => _bucket;
}
