import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'content_package_service.dart';

class ContentDeliveryRepository {
  ContentDeliveryRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  static const bucket = 'exam-content';
  static const _maxCacheBytes = 16 * 1024 * 1024;
  static const _maxPackageBytes = 25 * 1024 * 1024;
  static const _maxTursoPackageBytes = 4 * 1024 * 1024;
  static const _maxUncompressedBytes = 16 * 1024 * 1024;
  final SupabaseClient _client;
  final LinkedHashMap<String, Uint8List> _memoryCache = LinkedHashMap();
  final Map<String, Future<Uint8List>> _pendingDownloads = {};
  int _cachedBytes = 0;

  Future<Map<String, dynamic>> uploadExamPackage({
    required String examId,
    String? examVersionId,
    required String fileName,
    required ContentPackage package,
  }) async {
    if (_client.auth.currentSession == null) {
      throw const AuthException('Faça login para publicar.');
    }
    if (package.bytes.isEmpty ||
        package.bytes.length > _maxTursoPackageBytes ||
        package.uncompressedBytes < 1 ||
        package.uncompressedBytes > _maxUncompressedBytes) {
      throw const FormatException(
        'Pacote de prova excede os limites permitidos.',
      );
    }
    if (examVersionId == null || examVersionId.isEmpty) {
      throw const FormatException(
        'Pacotes Turso precisam estar vinculados a uma versão da prova.',
      );
    }

    final response = await _client.functions.invoke(
      'turso-packages',
      body: {
        'action': 'upload',
        'examId': examId,
        'examVersionId': examVersionId,
        'originalName': fileName,
        'sha256': package.sha256,
        'uncompressedBytes': package.uncompressedBytes,
        'packageBase64': base64Encode(package.bytes),
      },
    );
    if (response.data is! Map) {
      throw const FormatException(
        'O serviço de pacotes retornou metadados inválidos.',
      );
    }
    final data = Map<String, dynamic>.from(response.data as Map);
    if (data['provider'] != 'turso' ||
        data['sha256'] != package.sha256 ||
        data['exam_id'] != examId ||
        data['exam_version_id'] != examVersionId) {
      throw const FormatException(
        'O serviço de pacotes retornou metadados diferentes do envio.',
      );
    }
    return data;
  }

  Future<Uint8List> downloadPackage(String fileId) async {
    final cached = _memoryCache.remove(fileId);
    if (cached != null) {
      _memoryCache[fileId] = cached;
      return cached;
    }
    final pending = _pendingDownloads[fileId];
    if (pending != null) return pending;
    final future = _downloadAndCache(fileId);
    _pendingDownloads[fileId] = future;
    try {
      return await future;
    } finally {
      if (identical(_pendingDownloads[fileId], future)) {
        _pendingDownloads.remove(fileId);
      }
    }
  }

  Future<List<Map<String, dynamic>>> readyPackagesForExam(
    String examId, {
    String? examVersionId,
  }) async {
    var request = _client
        .from('content_files')
        .select('id,original_name,created_at,provider,exam_version_id')
        .eq('exam_id', examId)
        .eq('status', 'ready');
    if (examVersionId != null && examVersionId.isNotEmpty) {
      request = request.or(
        'exam_version_id.eq.$examVersionId,exam_version_id.is.null',
      );
    }
    return List<Map<String, dynamic>>.from(
      await request
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 15)),
    );
  }

  Future<Uint8List> _downloadAndCache(String fileId) async {
    final metadata = await _client
        .from('content_files')
        .select(
          'provider,object_key,sha256,compressed_bytes,uncompressed_bytes',
        )
        .eq('id', fileId)
        .eq('status', 'ready')
        .single();
    final expectedSize = (metadata['compressed_bytes'] as num?)?.toInt();
    final expectedUncompressed = (metadata['uncompressed_bytes'] as num?)
        ?.toInt();
    if (expectedSize == null ||
        expectedSize < 1 ||
        expectedSize > _maxPackageBytes ||
        expectedUncompressed == null ||
        expectedUncompressed < 1 ||
        expectedUncompressed > _maxUncompressedBytes) {
      throw const FormatException('Pacote de prova excede o limite permitido.');
    }
    final Uint8List bytes;
    final provider = metadata['provider'] ?? 'supabase_storage';
    if (provider == 'turso') {
      final response = await _client.functions.invoke(
        'turso-packages',
        body: {'action': 'download', 'fileId': fileId},
        headers: const {'accept': 'application/octet-stream'},
      );
      if (response.data is! Uint8List) {
        throw const FormatException(
          'O serviço de pacotes retornou conteúdo inválido.',
        );
      }
      bytes = response.data as Uint8List;
    } else if (provider == 'supabase_storage') {
      bytes = await _client.storage
          .from(bucket)
          .download(metadata['object_key'] as String);
    } else {
      throw const FormatException('Provedor do pacote não reconhecido.');
    }
    if (bytes.length != expectedSize ||
        sha256.convert(bytes).toString() != metadata['sha256']) {
      throw const FormatException(
        'O pacote baixado não passou na verificação de integridade.',
      );
    }
    if (bytes.length <= _maxCacheBytes) {
      while (_cachedBytes + bytes.length > _maxCacheBytes) {
        final oldest = _memoryCache.keys.first;
        _cachedBytes -= _memoryCache.remove(oldest)!.length;
      }
      _memoryCache[fileId] = bytes;
      _cachedBytes += bytes.length;
    }
    return bytes;
  }
}
