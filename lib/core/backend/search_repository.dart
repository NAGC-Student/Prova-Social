import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/exam.dart';
import 'exam_repository.dart';

class SearchResult {
  const SearchResult({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.sourceName,
    required this.sourceType,
    required this.year,
    required this.board,
    required this.institution,
    required this.instance,
    required this.durationMinutes,
    required this.attemptsCount,
    required this.createdAt,
    required this.authorDisplayName,
    required this.rank,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final String sourceName;
  final String sourceType;
  final int? year;
  final String? board;
  final String? institution;
  final String? instance;
  final int durationMinutes;
  final int attemptsCount;
  final DateTime createdAt;
  final String? authorDisplayName;
  final double rank;
}

abstract interface class SearchRepository {
  Future<List<Exam>> searchExamsAsModels({
    required String query,
    String? category,
    int? year,
    String? board,
    String? sourceType,
    String? disciplina,
    String? institution,
    String? instance,
    String? author,
    int limit = 20,
    int offset = 0,
  });
}

class SupabaseSearchRepository implements SearchRepository {
  SupabaseSearchRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<SearchResult>> searchExams({
    required String query,
    String? category,
    int? year,
    String? board,
    String? sourceType,
    String? disciplina,
    String? institution,
    String? instance,
    String? author,
    int limit = 20,
    int offset = 0,
  }) async {
    final results = await _client
        .rpc(
          'search_exams',
          params: {
            'p_query': query,
            'p_category': category,
            'p_year': year,
            'p_board': board,
            'p_source_type': sourceType,
            'p_disciplina': disciplina,
            'p_institution': institution,
            'p_instance': instance,
            'p_author': author,
            'p_limit': limit,
            'p_offset': offset,
          },
        )
        .timeout(const Duration(seconds: 15));

    return List<Map<String, dynamic>>.from(results)
        .map(
          (row) => SearchResult(
            id: row['id'] as String,
            title: row['title'] as String,
            description: row['description'] as String,
            category: row['category'] as String,
            sourceName: row['source_name'] as String,
            sourceType: row['source_type'] as String,
            year: (row['year'] as num?)?.toInt(),
            board: row['board'] as String?,
            institution: row['institution'] as String?,
            instance: row['instance'] as String?,
            durationMinutes: row['duration_minutes'] as int,
            attemptsCount: row['attempts_count'] as int,
            createdAt: DateTime.parse(row['created_at'] as String),
            authorDisplayName: row['author_display_name'] as String?,
            rank: (row['rank'] as num).toDouble(),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<Exam>> searchExamsAsModels({
    required String query,
    String? category,
    int? year,
    String? board,
    String? sourceType,
    String? disciplina,
    String? institution,
    String? instance,
    String? author,
    int limit = 20,
    int offset = 0,
  }) async {
    final results = await searchExams(
      query: query,
      category: category,
      year: year,
      board: board,
      sourceType: sourceType,
      disciplina: disciplina,
      institution: institution,
      instance: instance,
      author: author,
      limit: limit,
      offset: offset,
    );

    // Fetch full exam details for each result
    final examIds = results.map((r) => r.id).toList();
    if (examIds.isEmpty) return const [];

    final rows = await _client
        .from('exams')
        .select(
          'id,title,description,category,source_name,source_type,source_url,year,'
          'board,institution,instance,'
          'duration_minutes,attempts_count,created_at,current_version_id,'
          'profiles!exams_author_id_fkey(display_name),'
          'questions(id,exam_id,position,topic,statement,options,question_type,created_at,stable_id),'
          'exam_media(asset_id,question_position,role,alt_text,'
          'media_assets(id,object_key,mime_type,sha256))',
        )
        .inFilter('id', examIds)
        .eq('status', 'published')
        .eq('is_public', true)
        .order('created_at', ascending: false)
        .order('position', ascending: true, referencedTable: 'questions')
        .timeout(const Duration(seconds: 15));

    final examMap = <String, Map<String, dynamic>>{};
    for (final row in List<Map<String, dynamic>>.from(rows)) {
      examMap[row['id'] as String] = row;
    }

    return results
        .map((result) {
          final row = examMap[result.id];
          if (row == null) return null;
          return ExamRepository.mapPublishedExam(row, _embeddedQuestions(row));
        })
        .whereType<Exam>()
        .toList(growable: false);
  }

  static List<Map<String, dynamic>> _embeddedQuestions(
    Map<String, dynamic> row,
  ) => List<Map<String, dynamic>>.from(
    (row['questions'] as List<dynamic>? ?? const []).whereType<Map>(),
  );
}
