import 'package:supabase_flutter/supabase_flutter.dart';

class MediaRights {
  const MediaRights({this.authorName, this.license, this.sourceUrl});

  final String? authorName;
  final String? license;
  final String? sourceUrl;

  Map<String, dynamic> toJson() => {
    if (authorName != null) 'author_name': authorName,
    if (license != null) 'license': license,
    if (sourceUrl != null) 'source_url': sourceUrl,
  };

  MediaRights copyWith({
    String? authorName,
    String? license,
    String? sourceUrl,
  }) => MediaRights(
    authorName: authorName ?? this.authorName,
    license: license ?? this.license,
    sourceUrl: sourceUrl ?? this.sourceUrl,
  );

  bool get hasRequiredFields =>
      authorName?.isNotEmpty == true &&
      license?.isNotEmpty == true &&
      sourceUrl?.isNotEmpty == true;
}

abstract class MediaRightsStore {
  Future<MediaRights> get(String mediaAssetId);
  Future<void> set(String mediaAssetId, MediaRights rights);
  Future<void> delete(String mediaAssetId);
}

class SupabaseMediaRightsRepository implements MediaRightsStore {
  SupabaseMediaRightsRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<MediaRights> get(String mediaAssetId) async {
    final row = await _client
        .from('media_assets')
        .select('author_name,license,source_url')
        .eq('id', mediaAssetId)
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    if (row == null) return const MediaRights();
    return MediaRights(
      authorName: row['author_name'] as String?,
      license: row['license'] as String?,
      sourceUrl: row['source_url'] as String?,
    );
  }

  @override
  Future<void> set(String mediaAssetId, MediaRights rights) async {
    await _client
        .from('media_assets')
        .update(rights.toJson())
        .eq('id', mediaAssetId)
        .timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> delete(String mediaAssetId) async {
    await _client
        .from('media_assets')
        .update({'author_name': null, 'license': null, 'source_url': null})
        .eq('id', mediaAssetId)
        .timeout(const Duration(seconds: 15));
  }
}
