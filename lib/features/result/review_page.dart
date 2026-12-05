import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/navigation/share_link_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/question_media_gallery.dart';
import '../../core/widgets/source_badge.dart';
import '../../domain/models/exam.dart';

enum QuestionState { all, wrong, correct, notAnswered, noKey }

class ReviewPage extends StatefulWidget {
  const ReviewPage({required this.result, super.key});

  final ExamResult result;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  QuestionState _activeFilter = QuestionState.all;
  bool _groupByTopic = false;

  List<String> get _visibleQuestionIds {
    final result = widget.result;
    return [
      for (final question in result.versionedQuestions)
        if (_matches(result, question)) question.id,
    ];
  }

  bool _matches(ExamResult result, Question question) {
    final selected = result.answers[question.id];
    return switch (_activeFilter) {
      QuestionState.all => true,
      QuestionState.wrong =>
        selected != null &&
            question.hasCorrectAnswer &&
            selected != question.correctIndex,
      QuestionState.correct =>
        selected != null && selected == question.correctIndex,
      QuestionState.notAnswered => selected == null,
      QuestionState.noKey => !question.hasCorrectAnswer,
    };
  }

  Map<String, List<String>> get _questionsByTopic {
    final result = widget.result;
    final visibleIds = _visibleQuestionIds.toSet();
    final Map<String, List<String>> grouped = {};
    for (final question in result.versionedQuestions) {
      if (!visibleIds.contains(question.id)) continue;
      final topic = question.topic.trim().isEmpty ? 'Geral' : question.topic;
      grouped.putIfAbsent(topic, () => []).add(question.id);
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final visibleIds = _visibleQuestionIds;
    final noKey = result.versionedQuestions
        .where((question) => !question.hasCorrectAnswer)
        .length;
    return Scaffold(
      appBar: AppBar(title: const Text('Revisão das questões')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SourceBadge(
                sourceType: result.exam.sourceType,
                sourceName: result.exam.author,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                for (final state in QuestionState.values) ...[
                  if (state != QuestionState.all)
                    const SizedBox(width: AppSpacing.xs),
                  FilterChip(
                    label: Text(_label(state)),
                    selected: _activeFilter == state,
                    onSelected: (_) => setState(() => _activeFilter = state),
                  ),
                ],
                const SizedBox(width: AppSpacing.sm),
                FilterChip(
                  label: Text(
                    _groupByTopic ? 'Agrupar por assunto' : 'Lista simples',
                  ),
                  selected: _groupByTopic,
                  onSelected: (_) =>
                      setState(() => _groupByTopic = !_groupByTopic),
                  avatar: Icon(
                    _groupByTopic ? Icons.folder_rounded : Icons.list_rounded,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _Count(label: 'Certas', value: result.correct),
                _Count(label: 'Erradas', value: result.wrongQuestionIds.length),
                _Count(label: 'Em branco', value: result.unanswered),
                if (noKey > 0) _Count(label: 'Sem gabarito', value: noKey),
                _Count(label: 'Exibidas', value: visibleIds.length),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: visibleIds.isEmpty
                ? Center(
                    child: Text(
                      'Nenhuma questão ${_emptyFilterLabel(_activeFilter)}.',
                    ),
                  )
                : _groupByTopic
                ? _buildGroupedList(result)
                : _buildSimpleList(result, visibleIds),
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleList(ExamResult result, List<String> visibleIds) =>
      ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: visibleIds.length,
        itemBuilder: (context, listIndex) {
          final questionId = visibleIds[listIndex];
          final globalIndex = result.versionedQuestions.indexWhere(
            (q) => q.id == questionId,
          );
          return _buildQuestionCard(result, questionId, globalIndex + 1);
        },
      );

  Widget _buildGroupedList(ExamResult result) {
    final grouped = _questionsByTopic;
    final topics = grouped.keys.toList()..sort();
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: topics.length,
      itemBuilder: (context, topicIndex) {
        final topic = topics[topicIndex];
        final questionIds = grouped[topic]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                topic,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            ...questionIds.asMap().entries.map((entry) {
              final _ = entry.key;
              final questionId = entry.value;
              final globalIndex = result.versionedQuestions.indexWhere(
                (q) => q.id == questionId,
              );
              return _buildQuestionCard(result, questionId, globalIndex + 1);
            }),
            if (topicIndex < topics.length - 1) const Divider(height: 24),
          ],
        );
      },
    );
  }

  Widget _buildQuestionCard(
    ExamResult result,
    String questionId,
    int questionNumber,
  ) {
    final question = result.versionedQuestions.firstWhere(
      (q) => q.id == questionId,
    );
    final selected = result.answers[questionId];
    final isCorrect = selected != null && selected == question.correctIndex;
    final isWrong =
        selected != null &&
        question.correctIndex != null &&
        selected != question.correctIndex;
    final answer = question.isDiscursive
        ? 'Resposta discursiva não registrada.'
        : selected == null
        ? 'Em branco'
        : question.options[selected];
    final key = question.isDiscursive
        ? question.expectedAnswer ?? 'Resposta esperada não informada'
        : question.correctIndex == null
        ? 'Gabarito indisponível'
        : question.options[question.correctIndex!];
    final status = question.isDiscursive
        ? 'Discursiva · revisar manualmente'
        : !question.hasCorrectAnswer
        ? 'Sem gabarito'
        : isCorrect
        ? 'Correta'
        : isWrong
        ? 'Errada'
        : selected == null
        ? 'Em branco'
        : 'Resposta correta não informada';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  question.isDiscursive
                      ? Icons.subject_rounded
                      : isCorrect
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  color: question.isDiscursive
                      ? Theme.of(context).colorScheme.secondary
                      : isCorrect
                      ? EmeraldColors.primary
                      : Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Questão $questionNumber · $status',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (result.markedForReview.contains(questionId))
                  const Tooltip(
                    message: 'Marcada para revisão',
                    child: Icon(Icons.bookmark_rounded),
                  ),
                IconButton(
                  tooltip: 'Copiar link da questão',
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text: ShareLinkService.question(
                          result.exam.id,
                          question.stableId ?? question.id,
                        ).toString(),
                      ),
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link da questão copiado.')),
                    );
                  },
                  icon: const Icon(Icons.ios_share_rounded),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(question.statement),
            if (question.media.isNotEmpty) ...[
              const SizedBox(height: 12),
              QuestionMediaGallery(media: question.media),
            ],
            const SizedBox(height: 10),
            _Answer(
              label: 'Sua resposta',
              value: answer,
              question: question,
              optionIndex: selected,
            ),
            if (!isCorrect)
              _Answer(
                label: question.isDiscursive
                    ? 'Resposta esperada'
                    : 'Resposta correta',
                value: key,
                question: question,
                optionIndex: question.correctIndex,
              ),
            if (question.rubric?.trim().isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Critérios de correção: ${question.rubric}'),
              ),
            if (question.explanation?.trim().isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Explicação: ${question.explanation}'),
              ),
          ],
        ),
      ),
    );
  }

  static String _label(QuestionState state) => switch (state) {
    QuestionState.all => 'Todas',
    QuestionState.wrong => 'Erradas',
    QuestionState.correct => 'Certas',
    QuestionState.notAnswered => 'Em branco',
    QuestionState.noKey => 'Sem resposta correta',
  };

  static String _emptyFilterLabel(QuestionState state) => switch (state) {
    QuestionState.all => 'disponíveis',
    QuestionState.wrong => 'erradas',
    QuestionState.correct => 'corretas',
    QuestionState.notAnswered => 'em branco',
    QuestionState.noKey => 'sem resposta correta',
  };
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Text('$label: $value');
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.label,
    required this.value,
    this.question,
    this.optionIndex,
  });
  final String label;
  final String value;
  final Question? question;
  final int? optionIndex;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: $value'),
        if (question != null && optionIndex != null)
          QuestionOptionContent(question: question!, optionIndex: optionIndex!),
      ],
    ),
  );
}
