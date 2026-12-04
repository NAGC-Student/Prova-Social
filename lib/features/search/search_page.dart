import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backend/community_repository.dart';
import '../../core/backend/search_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/exam_list_tile.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/emerald_backdrop.dart';
import '../../core/widgets/skeleton.dart';
import '../../domain/models/exam.dart';
import '../community/communities_page.dart';
import 'exam_source_directory.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    required this.onOpen,
    this.onSignIn,
    this.repository,
    this.search,
    this.openExternalSearch,
    super.key,
  });
  final ValueChanged<Exam> onOpen;
  final VoidCallback? onSignIn;
  final SearchRepository? repository;
  final Future<List<Exam>> Function(String query)? search;
  final Future<bool> Function(Uri uri)? openExternalSearch;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class ExamSearchFilters {
  const ExamSearchFilters({
    this.year,
    this.category,
    this.source,
    this.board,
    this.institution,
    this.instance,
    this.topic,
    this.author,
  });

  final int? year;
  final String? category;
  final String? source;
  final String? board;
  final String? institution;
  final String? instance;
  final String? topic;
  final String? author;

  List<Exam> apply(Iterable<Exam> exams) => exams
      .where((exam) {
        if (year != null && exam.year != year) return false;
        if (category != null && exam.category != category) return false;
        if (source != null && exam.sourceType.name != source) return false;
        if (board != null && exam.board != board) return false;
        if (institution != null && exam.institution != institution) {
          return false;
        }
        if (instance != null && exam.instance != instance) return false;
        if (author != null && exam.uploaderName != author) return false;
        if (topic != null &&
            !exam.questions.any((question) => question.topic == topic)) {
          return false;
        }
        return true;
      })
      .toList(growable: false);

  int get activeCount => [
    year,
    category,
    source,
    board,
    institution,
    instance,
    topic,
    author,
  ].where((value) => value != null).length;
}

Future<ExamSearchFilters?> showExamSearchFilters({
  required BuildContext context,
  required Iterable<Exam> exams,
  ExamSearchFilters initial = const ExamSearchFilters(),
  String title = 'Filtrar resultados encontrados',
}) {
  final candidates = exams.toList(growable: false);
  final years =
      candidates.map((exam) => exam.year).whereType<int>().toSet().toList()
        ..sort((first, second) => second.compareTo(first));
  final categories =
      candidates
          .map((exam) => exam.category)
          .where((value) => value.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  const sources = ['official', 'community', 'unverified'];
  final boards =
      candidates
          .map((exam) => exam.board)
          .whereType<String>()
          .where((value) => value.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  final institutions =
      candidates
          .map((exam) => exam.institution)
          .whereType<String>()
          .where((value) => value.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  final instances =
      candidates
          .map((exam) => exam.instance)
          .whereType<String>()
          .where((value) => value.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  final authors =
      candidates
          .map((exam) => exam.uploaderName)
          .whereType<String>()
          .where((name) => name.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  final topics =
      candidates
          .expand((exam) => exam.questions.map((question) => question.topic))
          .where((value) => value.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  var yearFilter = initial.year;
  var categoryFilter = initial.category;
  var sourceFilter = initial.source;
  var boardFilter = initial.board;
  var institutionFilter = initial.institution;
  var instanceFilter = initial.instance;
  var topicFilter = initial.topic;
  var authorFilter = initial.author;

  return showModalBottomSheet<ExamSearchFilters>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, updateSheet) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                _FilterDropdown(
                  label: 'Ano',
                  value: yearFilter?.toString(),
                  options: years.map((year) => year.toString()).toList(),
                  onChanged: (value) => updateSheet(() {
                    yearFilter = int.tryParse(value ?? '');
                  }),
                ),
                _FilterDropdown(
                  label: 'Categoria',
                  value: categoryFilter,
                  options: categories,
                  onChanged: (value) =>
                      updateSheet(() => categoryFilter = value),
                ),
                if (boards.isNotEmpty)
                  _FilterDropdown(
                    label: 'Banca',
                    value: boardFilter,
                    options: boards,
                    onChanged: (value) =>
                        updateSheet(() => boardFilter = value),
                  ),
                if (institutions.isNotEmpty)
                  _FilterDropdown(
                    label: 'Instituição',
                    value: institutionFilter,
                    options: institutions,
                    onChanged: (value) =>
                        updateSheet(() => institutionFilter = value),
                  ),
                if (instances.isNotEmpty)
                  _FilterDropdown(
                    label: 'Etapa / caderno',
                    value: instanceFilter,
                    options: instances,
                    onChanged: (value) =>
                        updateSheet(() => instanceFilter = value),
                  ),
                _FilterDropdown(
                  label: 'Procedência',
                  value: sourceFilter,
                  options: sources,
                  optionLabels: const {
                    'official': 'Fonte oficial',
                    'community': 'Enviada pela comunidade',
                    'unverified': 'Fonte não verificada',
                  },
                  onChanged: (value) => updateSheet(() => sourceFilter = value),
                ),
                _FilterDropdown(
                  label: 'Assunto',
                  value: topicFilter,
                  options: topics,
                  onChanged: (value) => updateSheet(() => topicFilter = value),
                ),
                if (authors.isNotEmpty)
                  _FilterDropdown(
                    label: 'Autor',
                    value: authorFilter,
                    options: authors,
                    onChanged: (value) =>
                        updateSheet(() => authorFilter = value),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    ExamSearchFilters(
                      year: yearFilter,
                      category: categoryFilter,
                      source: sourceFilter,
                      board: boardFilter,
                      institution: institutionFilter,
                      instance: instanceFilter,
                      topic: topicFilter,
                      author: authorFilter,
                    ),
                  ),
                  child: const Text('Aplicar filtros'),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, const ExamSearchFilters()),
                  child: const Text('Limpar filtros'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _SearchPageState extends State<SearchPage> {
  static const _recentSearchesKey = 'search_recent_queries_v1';
  static const _topicExamples = [
    ('Português', Icons.translate_rounded),
    ('Direito Constitucional', Icons.balance_rounded),
    ('Matemática', Icons.calculate_outlined),
    ('Informática', Icons.laptop_mac_rounded),
  ];
  final _queryController = TextEditingController();
  Timer? _debounce;
  int _revision = 0;
  bool _loading = false;
  bool _hasMore = false;
  bool _loadingMore = false;
  String? _loadMoreError;
  String _query = '';
  String? _error;
  String? _sourceError;
  String? _openingSource;
  List<Exam> _results = [];
  List<Exam> _filterOptions = [];
  List<String> _recentQueries = const [];
  int? _yearFilter;
  String? _categoryFilter;
  String? _sourceFilter;
  String? _boardFilter;
  String? _institutionFilter;
  String? _instanceFilter;
  String? _topicFilter;
  String? _authorFilter;

  SearchRepository get _repository =>
      widget.repository ?? SupabaseSearchRepository();

  @override
  void initState() {
    super.initState();
    _loadRecentQueries();
  }

  List<Exam> get _filteredResults => ExamSearchFilters(
    year: _yearFilter,
    category: _categoryFilter,
    source: _sourceFilter,
    board: _boardFilter,
    institution: _institutionFilter,
    instance: _instanceFilter,
    topic: _topicFilter,
    author: _authorFilter,
  ).apply(_results);

  int get _activeFilterCount => [
    _yearFilter,
    _categoryFilter,
    _sourceFilter,
    _boardFilter,
    _institutionFilter,
    _instanceFilter,
    _topicFilter,
    _authorFilter,
  ].where((value) => value != null).length;

  Future<void> _loadRecentQueries() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(
        () => _recentQueries =
            preferences.getStringList(_recentSearchesKey) ?? const [],
      );
    } catch (error, stackTrace) {
      debugPrint('[SEARCH_HISTORY] leitura falhou: ${error.runtimeType}');
      debugPrint('[SEARCH_HISTORY] stack: $stackTrace');
    }
  }

  Future<void> _rememberQuery(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return;
    final updated = [
      normalized,
      ..._recentQueries.where(
        (item) => item.toLowerCase() != normalized.toLowerCase(),
      ),
    ].take(8).toList(growable: false);
    try {
      final saved = await (await SharedPreferences.getInstance()).setStringList(
        _recentSearchesKey,
        updated,
      );
      if (!saved) throw StateError('A preferência recusou a gravação.');
      if (mounted) setState(() => _recentQueries = updated);
    } catch (error, stackTrace) {
      debugPrint('[SEARCH_HISTORY] gravação falhou: ${error.runtimeType}');
      debugPrint('[SEARCH_HISTORY] stack: $stackTrace');
    }
  }

  void _change(String value) {
    _query = value.trim();
    if (_queryController.text != value) {
      _queryController.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    final revision = ++_revision;
    _debounce?.cancel();
    setState(() {
      _loading = _query.isNotEmpty;
      _error = null;
      _sourceError = null;
      _openingSource = null;
      _results = [];
      _filterOptions = [];
      _hasMore = false;
      _loadMoreError = null;
      _yearFilter = null;
      _categoryFilter = null;
      _sourceFilter = null;
      _boardFilter = null;
      _institutionFilter = null;
      _instanceFilter = null;
      _topicFilter = null;
      _authorFilter = null;
    });
    if (_query.isEmpty) return;
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _run(_query, revision),
    );
  }

  void _submitSearch(String value) {
    final query = value.trim();
    if (query.isEmpty) return;
    _debounce?.cancel();
    _query = query;
    _queryController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _error = null;
      _sourceError = null;
      _openingSource = null;
    });
    unawaited(_run(query, revision));
  }

  Future<void> _run(String query, int revision) async {
    try {
      final injectedSearch = widget.search;
      final results = injectedSearch != null
          ? await injectedSearch(query)
          : await _repository.searchExamsAsModels(
              query: query,
              category: _categoryFilter,
              year: _yearFilter,
              board: _boardFilter,
              sourceType: _sourceFilter,
              disciplina: _topicFilter,
              institution: _institutionFilter,
              instance: _instanceFilter,
              author: _authorFilter,
              limit: 21,
            );
      if (!mounted || revision != _revision) return;
      setState(() {
        _results = results.take(20).toList(growable: false);
        _hasMore = injectedSearch == null && results.length > 20;
        _loadMoreError = null;
        if (_activeFilterCount == 0) _filterOptions = results;
        _loading = false;
      });
      unawaited(_rememberQuery(query));
    } catch (error, stackTrace) {
      debugPrint('[SEARCH] consulta falhou: ${error.runtimeType}');
      debugPrint('[SEARCH] stack: $stackTrace');
      if (!mounted || revision != _revision) return;
      setState(() {
        _error = 'Não foi possível pesquisar. Verifique a conexão.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || widget.search != null) return;
    final revision = _revision;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final next = await _repository.searchExamsAsModels(
        query: _query,
        category: _categoryFilter,
        year: _yearFilter,
        board: _boardFilter,
        sourceType: _sourceFilter,
        disciplina: _topicFilter,
        institution: _institutionFilter,
        instance: _instanceFilter,
        author: _authorFilter,
        limit: 21,
        offset: _results.length,
      );
      if (!mounted || revision != _revision) return;
      setState(() {
        _results = [..._results, ...next.take(20)];
        if (_activeFilterCount == 0) {
          _filterOptions = [..._filterOptions, ...next.take(20)];
        }
        _hasMore = next.length > 20;
        _loadingMore = false;
      });
    } catch (error, stackTrace) {
      debugPrint('[SEARCH] próxima página falhou: ${error.runtimeType}');
      debugPrint('[SEARCH] stack: $stackTrace');
      if (!mounted || revision != _revision) return;
      setState(() {
        _loadingMore = false;
        _loadMoreError = 'Não foi possível carregar mais provas.';
      });
    }
  }

  Future<void> _openFilters() async {
    final filters = await showExamSearchFilters(
      context: context,
      exams: _filterOptions.isEmpty ? _results : _filterOptions,
      initial: ExamSearchFilters(
        year: _yearFilter,
        category: _categoryFilter,
        source: _sourceFilter,
        board: _boardFilter,
        institution: _institutionFilter,
        instance: _instanceFilter,
        topic: _topicFilter,
        author: _authorFilter,
      ),
    );
    if (filters == null || !mounted) return;
    setState(() {
      _yearFilter = filters.year;
      _categoryFilter = filters.category;
      _sourceFilter = filters.source;
      _boardFilter = filters.board;
      _institutionFilter = filters.institution;
      _instanceFilter = filters.instance;
      _topicFilter = filters.topic;
      _authorFilter = filters.author;
    });
    if (_query.isNotEmpty) {
      final revision = ++_revision;
      setState(() => _loading = true);
      unawaited(_run(_query, revision));
    }
  }

  Future<void> _openSource(ExamSourceDirectoryEntry source) async {
    setState(() {
      _openingSource = source.name;
      _sourceError = null;
    });
    try {
      final uri = source.searchUri(_query);
      final opened =
          await (widget.openExternalSearch ??
              (uri) =>
                  launchUrl(uri, mode: LaunchMode.externalApplication))(uri);
      if (!mounted) return;
      setState(() {
        _openingSource = null;
        if (!opened) {
          _sourceError =
              'Não foi possível abrir a busca externa. Tente novamente.';
        }
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _openingSource = null;
        _sourceError =
            'Não foi possível abrir a busca externa. Tente novamente.';
      });
    } catch (error, stackTrace) {
      debugPrint('[EXTERNAL_SEARCH] falhou: ${error.runtimeType}');
      debugPrint('[EXTERNAL_SEARCH] stack: $stackTrace');
      if (!mounted) return;
      setState(() {
        _openingSource = null;
        _sourceError =
            'Não foi possível abrir a busca externa. Tente novamente.';
      });
    }
  }

  Widget _buildInitialSearchContent() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    children: [
      if (_recentQueries.isNotEmpty) ...[
        Text('Buscas recentes', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final query in _recentQueries)
              ActionChip(
                label: Text(query),
                onPressed: () => _submitSearch(query),
              ),
          ],
        ),
        const SizedBox(height: 24),
      ],
      StudySurface(
        highlighted: true,
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: EmeraldColors.surfaceHighlight,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: EmeraldColors.borderHighlight),
              ),
              child: const Icon(
                Icons.lightbulb_outline_rounded,
                color: EmeraldColors.primaryLight,
                size: 29,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sugestões para começar',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Escolha um tema ou uma fonte para pesquisar.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.arrow_forward_rounded,
              color: EmeraldColors.primary,
            ),
          ],
        ),
      ),
      const SizedBox(height: 26),
      const _SearchSectionHeading(title: 'Temas'),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, constraints) {
          final spacing = 10.0;
          final columns = constraints.maxWidth < 440 ? 1 : 2;
          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final (topic, icon) in _topicExamples)
                SizedBox(
                  width: itemWidth,
                  child: _SuggestionTile(
                    icon: icon,
                    label: topic,
                    onTap: () => _submitSearch(topic),
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 26),
      const _SearchSectionHeading(title: 'Fontes oficiais'),
      const SizedBox(height: 12),
      for (final source in examSourceDirectory) ...[
        _SuggestionTile(
          icon: Icons.account_balance_outlined,
          label: source.name,
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _submitSearch(source.name),
        ),
        const SizedBox(height: 8),
      ],
    ],
  );

  Widget _buildNoResults() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Icon(
              EmptyStateVariants.noSearchResults.icon,
              size: 36,
              color: EmeraldColors.primaryLight,
            ),
            const SizedBox(height: 12),
            Text(
              'Nenhuma prova encontrada.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Não encontramos essa busca no catálogo público. Você pode '
              'consultar uma fonte oficial; os resultados abrem fora do app.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Confira a origem e a licença antes de importar qualquer material.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      if (_sourceError != null) ...[
        const SizedBox(height: 12),
        Text(
          _sourceError!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      const SizedBox(height: 12),
      const _SearchSectionHeading(title: 'Pesquisar em fontes oficiais'),
      const SizedBox(height: 8),
      for (final source in examSourceDirectory)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton.icon(
            onPressed: _openingSource == null
                ? () => unawaited(_openSource(source))
                : null,
            icon: _openingSource == source.name
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.open_in_new_rounded),
            label: Text(source.name),
          ),
        ),
    ],
  );

  @override
  void dispose() {
    _debounce?.cancel();
    _revision++;
    _queryController.dispose();
    super.dispose();
  }

  void _openCommunities() {
    final client = Supabase.instance.client;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommunitiesPage(
          store: SupabaseCommunityRepository(client: client),
          isSignedIn: client.auth.currentUser != null,
          onSignIn: widget.onSignIn ?? () {},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const BrandLockup(compact: true),
      actions: [
        IconButton(
          tooltip: 'Comunidades',
          onPressed: _openCommunities,
          icon: const Icon(Icons.groups_rounded),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'O que você quer estudar?',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(color: EmeraldColors.primaryLight),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
              child: TextField(
                controller: _queryController,
                autofocus: false,
                onChanged: _change,
                onSubmitted: _submitSearch,
                textInputAction: TextInputAction.search,
                maxLength: 120,
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) {
                      if (!isFocused || maxLength == null) return null;
                      final remaining = maxLength - currentLength;
                      if (remaining > 15) return null;
                      final message = remaining == 0
                          ? 'Você chegou ao limite de $maxLength caracteres.'
                          : 'Você pode digitar mais $remaining '
                                '${remaining == 1 ? 'caractere' : 'caracteres'}.';
                      return Text(
                        message,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      );
                    },
                decoration: InputDecoration(
                  hintText: 'Tema, prova, banca ou fonte',
                  prefixIcon: const Icon(Icons.search_rounded),
                  prefixIconColor: EmeraldColors.primaryLight,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 22,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpar pesquisa',
                          onPressed: () => _change(''),
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
            if (_loading)
              const LinearProgressIndicator(semanticsLabel: 'Pesquisando'),
            Expanded(
              child: _loading
                  ? ListView(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [const ExamListSkeleton(count: 3)],
                    )
                  : _query.isEmpty
                  ? _buildInitialSearchContent()
                  : _error != null
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        Icon(
                          Icons.wifi_off_rounded,
                          size: 32,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'A busca não conseguiu carregar os resultados.',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(_error!),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Tooltip(
                            message: 'Tentar novamente',
                            child: OutlinedButton.icon(
                              onPressed: () => _submitSearch(_query),
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Tentar novamente'),
                            ),
                          ),
                        ),
                      ],
                    )
                  : _query.isNotEmpty && _results.isEmpty
                  ? _buildNoResults()
                  : _query.isEmpty
                  ? const SizedBox.shrink()
                  : _filteredResults.isEmpty
                  ? EmptyState(
                      icon: Icons.filter_list_off_rounded,
                      title: 'Nenhuma prova combina com os filtros',
                      message: 'Altere ou limpe os filtros para ver mais resultados.',
                      secondaryActionLabel: 'Limpar filtros',
                      onSecondaryAction: () => setState(() {
                        _yearFilter = null;
                        _categoryFilter = null;
                        _sourceFilter = null;
                        _boardFilter = null;
                        _institutionFilter = null;
                        _instanceFilter = null;
                        _topicFilter = null;
                        _authorFilter = null;
                      }),
                    )
                  : ListView.separated(
                      key: PageStorageKey<int>(_revision),
                      itemCount:
                          _filteredResults.length +
                          1 +
                          (_hasMore || _loadingMore || _loadMoreError != null
                              ? 1
                              : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _hasMore
                                        ? '${_filteredResults.length}+ resultados'
                                        : _filteredResults.length == 1
                                        ? '1 resultado'
                                        : '${_filteredResults.length} resultados',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _openFilters,
                                  icon: const Icon(Icons.tune_rounded),
                                  label: Text(
                                    _activeFilterCount == 0
                                        ? 'Filtros'
                                        : 'Filtros ($_activeFilterCount)',
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        if (index > _filteredResults.length) {
                          if (_loadingMore) {
                            return const Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                children: [
                                  if (_loadMoreError != null) ...[
                                    Text(_loadMoreError!),
                                    const SizedBox(height: 8),
                                  ],
                                  OutlinedButton.icon(
                                    onPressed: _loadMore,
                                    icon: const Icon(Icons.expand_more_rounded),
                                    label: Text(
                                      _loadMoreError == null
                                          ? 'Mostrar mais provas'
                                          : 'Tentar novamente',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        final exam = _filteredResults[index - 1];
                        return ExamListTile(
                          exam: exam,
                          compact: true,
                          onTap: () => widget.onOpen(exam),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SearchSectionHeading extends StatelessWidget {
  const _SearchSectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 5,
        height: 30,
        decoration: BoxDecoration(
          color: EmeraldColors.primary,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
    ],
  );
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [EmeraldColors.surface, EmeraldColors.backgroundSecondary],
          ),
          border: Border.all(color: EmeraldColors.border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(icon, color: EmeraldColors.primaryLight, size: 23),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                IconTheme(
                  data: const IconThemeData(color: EmeraldColors.textSecondary),
                  child: trailing!,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.optionLabels = const {},
  });

  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;
  final Map<String, String> optionLabels;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      initialValue: value ?? '',
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: '', child: Text('Todos')),
        for (final option in options)
          DropdownMenuItem(
            value: option,
            child: Text(optionLabels[option] ?? option),
          ),
      ],
      onChanged: (selected) =>
          onChanged(selected == null || selected.isEmpty ? null : selected),
    ),
  );
}

Future<void> openGlobalSearch(
  BuildContext context,
  ValueChanged<Exam> onOpen, {
  VoidCallback? onSignIn,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => SearchPage(onOpen: onOpen, onSignIn: onSignIn),
  ),
);
