import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

enum CommunityStatus { suggested, active, dormant, archived, reopened }

CommunityStatus communityStatusFrom(String? raw) => switch (raw) {
  'active' => CommunityStatus.active,
  'dormant' => CommunityStatus.dormant,
  'archived' => CommunityStatus.archived,
  'reopened' => CommunityStatus.reopened,
  _ => CommunityStatus.suggested,
};

String communityStatusLabel(CommunityStatus status) => switch (status) {
  CommunityStatus.suggested => 'Sugerida',
  CommunityStatus.active => 'Ativa',
  CommunityStatus.dormant => 'Inativa',
  CommunityStatus.archived => 'Arquivada',
  CommunityStatus.reopened => 'Reaberta',
};

String communityStatusValue(CommunityStatus status) => switch (status) {
  CommunityStatus.suggested => 'suggested',
  CommunityStatus.active => 'active',
  CommunityStatus.dormant => 'dormant',
  CommunityStatus.archived => 'archived',
  CommunityStatus.reopened => 'reopened',
};

class Community {
  const Community({
    required this.id,
    required this.slug,
    required this.name,
    required this.description,
    required this.status,
    required this.memberCount,
    required this.isMember,
    this.lastActivityAt,
  });

  final String id;
  final String slug;
  final String name;
  final String description;
  final CommunityStatus status;
  final int memberCount;
  final bool isMember;
  final DateTime? lastActivityAt;
}

class CommunityCandidate {
  const CommunityCandidate({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.entityName,
    required this.signalCount,
    required this.uniqueUserCount,
    required this.status,
    this.suggestedCommunityId,
  });

  final String id;
  final String entityType;
  final String entityId;
  final String entityName;
  final int signalCount;
  final int uniqueUserCount;
  final String status;
  final String? suggestedCommunityId;
}

/// Contract for community data so the UI can be tested without Supabase.
abstract class CommunityStore {
  Future<List<Community>> list({
    bool onlyMine = false,
    bool includePublic = true,
  });
  Future<Community> create({required String name, required String description});
  Future<void> join(String communityId);
  Future<void> leave(String communityId);
  Future<void> setStatus(String communityId, CommunityStatus status);
  Future<void> updateLastActivity(String communityId);
  Future<Community?> getById(String communityId);
  Future<void> mergeCommunities(String sourceId, String targetId);
  Future<List<CommunityCandidate>> pendingCandidates({int minSignals = 2});
  Future<void> promoteCandidate(
    String candidateId,
    String ownerId,
    String slug,
    String name,
    String description,
  );
  Future<void> dismissCandidate(String candidateId);
  Future<void> recordIntentSignal({
    required String entityType,
    required String entityId,
    required String entityName,
    required String signalType,
  });
}

class SupabaseCommunityRepository implements CommunityStore {
  SupabaseCommunityRepository({
    SupabaseClient? client,
    String? Function()? currentUserId,
  }) : _client = client ?? Supabase.instance.client,
       _currentUserId = currentUserId ?? (() => _clientUserId(client));

  final SupabaseClient _client;
  final String? Function() _currentUserId;

  static String? _clientUserId(SupabaseClient? client) =>
      (client ?? Supabase.instance.client).auth.currentUser?.id;

  String? get _userId => _currentUserId();

  String _requireUserId() {
    final id = _userId;
    if (id == null) {
      throw const AuthException('Entre na sua conta para usar comunidades.');
    }
    return id;
  }

  @override
  Future<List<Community>> list({
    bool onlyMine = false,
    bool includePublic = true,
  }) async {
    final userId = _userId;
    var request = _client
        .from('communities')
        .select(
          'id,slug,name,description,status,owner_id,last_activity_at,'
          'community_members(user_id)',
        );

    if (onlyMine) {
      if (userId == null) return const [];
      request = request.eq('owner_id', userId);
    } else if (includePublic) {
      // Show active, suggested, dormant, reopened communities (not archived)
      request = request.inFilter('status', [
        'active',
        'suggested',
        'dormant',
        'reopened',
      ]);
    }

    final rows = await request
        .order('last_activity_at', ascending: false)
        .order('created_at', ascending: false)
        .limit(100)
        .timeout(const Duration(seconds: 15));

    return List<Map<String, dynamic>>.from(rows)
        .map((row) {
          final members = row['community_members'];
          final memberIds = members is List
              ? members
                    .whereType<Map<String, dynamic>>()
                    .map((m) => m['user_id'])
                    .whereType<String>()
                    .toSet()
              : <String>{};
          return Community(
            id: row['id'] as String,
            slug: row['slug'] as String,
            name: row['name'] as String,
            description: (row['description'] as String?) ?? '',
            status: communityStatusFrom(row['status'] as String?),
            memberCount: memberIds.length,
            isMember: userId != null && memberIds.contains(userId),
            lastActivityAt: row['last_activity_at'] != null
                ? DateTime.tryParse(row['last_activity_at'] as String)
                : null,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<Community> create({
    required String name,
    required String description,
  }) async {
    final userId = _requireUserId();
    final normalizedName = name.trim();
    if (normalizedName.length < 2 || normalizedName.length > 120) {
      throw ArgumentError.value(name, 'name', 'Use de 2 a 120 caracteres.');
    }
    final normalizedDescription = description.trim();
    if (normalizedDescription.length > 1000) {
      throw ArgumentError.value(
        description,
        'description',
        'Use até 1000 caracteres.',
      );
    }
    final slug = _slugify(normalizedName);
    final row = await _client
        .from('communities')
        .insert({
          'owner_id': userId,
          'slug': slug,
          'name': normalizedName,
          'description': normalizedDescription,
          'status': 'suggested',
        })
        .select('id,slug,name,description,status')
        .single()
        .timeout(const Duration(seconds: 15));
    final communityId = row['id'] as String;
    await _client
        .from('community_members')
        .insert({
          'community_id': communityId,
          'user_id': userId,
          'role': 'owner',
        })
        .timeout(const Duration(seconds: 15));
    return Community(
      id: communityId,
      slug: row['slug'] as String,
      name: row['name'] as String,
      description: (row['description'] as String?) ?? '',
      status: communityStatusFrom(row['status'] as String?),
      memberCount: 1,
      isMember: true,
    );
  }

  @override
  Future<void> join(String communityId) async {
    final userId = _requireUserId();
    await _client
        .from('community_members')
        .insert({
          'community_id': communityId,
          'user_id': userId,
          'role': 'member',
        })
        .timeout(const Duration(seconds: 15));
    // Update last activity
    await updateLastActivity(communityId);
  }

  @override
  Future<void> leave(String communityId) async {
    final userId = _requireUserId();
    await _client
        .from('community_members')
        .delete()
        .eq('community_id', communityId)
        .eq('user_id', userId)
        .timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> setStatus(String communityId, CommunityStatus status) async {
    _requireUserId();
    await _client
        .from('communities')
        .update({
          'status': communityStatusValue(status),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', communityId)
        .timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> updateLastActivity(String communityId) async {
    await _client
        .rpc(
          'touch_community_activity',
          params: {'p_community_id': communityId},
        )
        .timeout(const Duration(seconds: 5));
  }

  @override
  Future<Community?> getById(String communityId) async {
    final userId = _userId;
    final row = await _client
        .from('communities')
        .select(
          'id,slug,name,description,status,owner_id,last_activity_at,'
          'community_members(user_id)',
        )
        .eq('id', communityId)
        .maybeSingle()
        .timeout(const Duration(seconds: 15));

    if (row == null) return null;

    final members = row['community_members'];
    final memberIds = members is List
        ? members
              .whereType<Map<String, dynamic>>()
              .map((m) => m['user_id'])
              .whereType<String>()
              .toSet()
        : <String>{};

    return Community(
      id: row['id'] as String,
      slug: row['slug'] as String,
      name: row['name'] as String,
      description: (row['description'] as String?) ?? '',
      status: communityStatusFrom(row['status'] as String?),
      memberCount: memberIds.length,
      isMember: userId != null && memberIds.contains(userId),
      lastActivityAt: row['last_activity_at'] != null
          ? DateTime.tryParse(row['last_activity_at'] as String)
          : null,
    );
  }

  @override
  Future<void> mergeCommunities(String sourceId, String targetId) async {
    final userId = _requireUserId();
    // Check if user is moderator of target
    final isMod = await _client
        .from('community_members')
        .select('role')
        .eq('community_id', targetId)
        .eq('user_id', userId)
        .inFilter('role', ['owner', 'moderator'])
        .maybeSingle()
        .timeout(const Duration(seconds: 15));

    if (isMod == null) {
      throw const AuthException('Apenas moderadores podem fundir comunidades.');
    }

    // Move members from source to target
    await _client
        .rpc(
          'merge_communities',
          params: {
            'p_source_id': sourceId,
            'p_target_id': targetId,
            'p_actor_id': userId,
          },
        )
        .timeout(const Duration(seconds: 15));
  }

  @override
  Future<List<CommunityCandidate>> pendingCandidates({
    int minSignals = 2,
  }) async {
    final rows = await _client
        .from('community_candidates')
        .select()
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .limit(50)
        .timeout(const Duration(seconds: 15));

    return List<Map<String, dynamic>>.from(rows)
        .map((row) {
          final signals = row['intent_signals'] as List<dynamic>? ?? [];
          final uniqueUsers = signals
              .whereType<Map<String, dynamic>>()
              .map((s) => s['user_id'] as String?)
              .whereType<String>()
              .toSet();
          return CommunityCandidate(
            id: row['id'] as String,
            entityType: row['entity_type'] as String,
            entityId: row['entity_id'] as String,
            entityName: row['entity_name'] as String,
            signalCount: signals.length,
            uniqueUserCount: uniqueUsers.length,
            status: row['status'] as String,
            suggestedCommunityId: row['suggested_community_id'] as String?,
          );
        })
        .where((c) => c.uniqueUserCount >= minSignals)
        .toList(growable: false);
  }

  @override
  Future<void> promoteCandidate(
    String candidateId,
    String ownerId,
    String slug,
    String name,
    String description,
  ) async {
    await _client
        .rpc(
          'promote_community_candidate',
          params: {
            'p_candidate_id': candidateId,
            'p_owner_id': ownerId,
            'p_slug': slug,
            'p_name': name,
            'p_description': description,
          },
        )
        .timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> dismissCandidate(String candidateId) async {
    _requireUserId();
    await _client
        .rpc(
          'dismiss_community_candidate',
          params: {'p_candidate_id': candidateId},
        )
        .timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> recordIntentSignal({
    required String entityType,
    required String entityId,
    required String entityName,
    required String signalType,
  }) async {
    final userId = _userId;
    if (userId == null) return; // Silent fail for anonymous users

    await _client
        .rpc(
          'find_or_create_community_candidate',
          params: {
            'p_entity_type': entityType,
            'p_entity_id': entityId,
            'p_entity_name': entityName,
            'p_user_id': userId,
            'p_signal_type': signalType,
          },
        )
        .timeout(const Duration(seconds: 10));
  }

  static String _slugify(String value) {
    final base = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final suffix = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return base.isEmpty ? 'comunidade-$suffix' : '$base-$suffix';
  }
}
