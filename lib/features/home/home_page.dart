import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/backend/digital_exam_service.dart';
import '../../core/backend/exam_repository.dart';
import '../../core/backend/local_exam_store.dart';
import '../../core/backend/attempt_sync_service.dart';
import '../../domain/models/exam.dart';
import '../quiz/quiz_page.dart';
import '../publish/publish_page.dart';
import '../auth/auth_page.dart';
import '../result/result_page.dart';
import '../search/search_page.dart';
import 'about_dialog.dart';
import 'home.dart';
import 'sync_status_sheet.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final repository = ExamRepository();
  final attemptSync = AttemptSyncService();
  int currentTab = 0;
  List<LocalExam> localExams = [];
  String? localError;
  bool resumedPublication = false;
  final saved = <String>{};
  List<Exam> exams = const [];
  ExamSearchFilters homeFilters = const ExamSearchFilters();
  List<Exam> savedExams = const [];
  ExamCatalogCursor? catalogCursor;
  bool catalogHasMore = false;
  bool loadingMoreExams = false;
  String? loadMoreError;
  List<PendingAttempt> pendingAttempts = const [];
  List<Exam> startedExams = const [];
  Map<String, ExamResult> completedAttempts = const {};
  bool loading = true;
  bool signingOut = false;
  String? loadError;
  StreamSubscription<AuthState>? authSubscription;
  final libraryKey = GlobalKey<LibraryPageState>();
  int _loadGeneration = 0;
  int _savedMutationVersion = 0;

  @override
  void initState() {
    super.initState();
    authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (_) {
        if (mounted) {
          setState(() {});
          _loadContent();
          unawaited(_loadAttempts());
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[AUTH_STATE] falhou: ${error.runtimeType}');
        debugPrint('[AUTH_STATE] stack: $stackTrace');
      },
    );
    _loadContent();
    unawaited(_loadAttempts());
  }

  @override
  void dispose() {
    authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadContent() async {
    final generation = ++_loadGeneration;
    final savedMutation = _savedMutationVersion;
    try {
      final page = await repository.publishedExamPage();
      final loadedSaved = await repository.savedExamIds();
      final loadedSavedExams = await repository.savedExamModels();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        exams = page.exams;
        catalogCursor = page.nextCursor;
        catalogHasMore = page.hasMore;
        loadingMoreExams = false;
        loadMoreError = null;
        if (savedMutation == _savedMutationVersion) {
          savedExams = loadedSavedExams;
          saved
            ..clear()
            ..addAll(loadedSaved);
        }
        loading = false;
        loadError = null;
      });
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          loading = false;
          loadError = 'Verifique sua conexão e tente carregar novamente.';
        });
      }
    }
  }

  Future<void> _setHomeFilters() async {
    final filters = await showExamSearchFilters(
      context: context,
      exams: exams,
      initial: homeFilters,
      title: 'Filtrar provas',
    );
    if (!mounted || filters == null) return;
    setState(() => homeFilters = filters);
  }

  void _clearHomeFilters() {
    setState(() => homeFilters = const ExamSearchFilters());
  }

  Future<void> _loadMoreExams() async {
    final cursor = catalogCursor;
    if (loadingMoreExams || !catalogHasMore || cursor == null) return;
    setState(() {
      loadingMoreExams = true;
      loadMoreError = null;
    });
    try {
      final page = await repository.publishedExamPage(after: cursor);
      if (!mounted) return;
      setState(() {
        final known = exams.map((exam) => exam.id).toSet();
        exams = [...exams, ...page.exams.where((exam) => known.add(exam.id))];
        catalogCursor = page.nextCursor;
        catalogHasMore = page.hasMore;
        loadingMoreExams = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loadingMoreExams = false;
        loadMoreError = 'Não foi possível carregar mais provas.';
      });
    }
  }

  Future<void> _loadLocal() async {
    try {
      final items = await LocalExamStore().load();
      if (!mounted) return;
      setState(() {
        localExams = items;
        localError = null;
      });
      final pending = items.where((e) => e.pendingPublication).firstOrNull;
      if (!resumedPublication &&
          pending != null &&
          Supabase.instance.client.auth.currentUser != null &&
          ModalRoute.of(context)?.isCurrent == true) {
        resumedPublication = true;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ImportReviewPage(
              title: pending.title,
              category: pending.category,
              source: pending.source,
              board: pending.board,
              institution: pending.institution,
              instance: pending.instance,
              sourceUrl: pending.sourceUrl,
              durationMinutes: pending.durationMinutes,
              year: pending.year,
              questions: pending.questions,
              localId: pending.id,
              pendingPublication: true,
              reviewIndex: pending.reviewIndex,
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => localError =
              'Não foi possível ler as provas locais. Tente novamente.',
        );
      }
    }
  }

  Future<void> _reloadAttempts() async {
    await _loadLocal();
    try {
      final started = await attemptSync.store.startedExams();
      final pending = await attemptSync.store.pending();
      final completed = await attemptSync.store.completed();
      if (mounted) {
        setState(() {
          pendingAttempts = pending;
          startedExams = started;
          completedAttempts = completed;
        });
      }
    } catch (_) {
      // O catálogo continua utilizável; a biblioteca tentará novamente depois.
    }
  }

  Future<void> _loadAttempts() async {
    await _reloadAttempts();
    try {
      await attemptSync.syncDue();
      final refreshedPending = await attemptSync.store.pending();
      final refreshedCompleted = await attemptSync.store.completed();
      if (mounted) {
        setState(() {
          pendingAttempts = refreshedPending;
          completedAttempts = refreshedCompleted;
        });
      }
    } catch (_) {
      // O catálogo continua utilizável; a biblioteca tentará novamente depois.
    }
  }

  void _selectTab(int value) => setState(() => currentTab = value);

  Future<bool> _ensureSignedIn() async {
    if (Supabase.instance.client.auth.currentUser != null) return true;
    await _openLogin();
    return mounted && Supabase.instance.client.auth.currentUser != null;
  }

  Future<bool> _toggleSave(String id) async {
    final wasSaved = saved.contains(id);
    if (!await _ensureSignedIn() || !mounted) return false;
    _savedMutationVersion++;
    setState(() {
      if (wasSaved) {
        saved.remove(id);
      } else {
        saved.add(id);
      }
    });
    try {
      if (wasSaved) {
        await repository.removeSavedExam(id);
      } else {
        await repository.saveExam(id);
      }
    } catch (_) {
      if (!mounted) return false;
      setState(() {
        if (wasSaved) {
          saved.add(id);
        } else {
          saved.remove(id);
        }
      });
      _savedMutationVersion++;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível salvar a prova. Tente novamente.'),
        ),
      );
      return false;
    }
    try {
      final loadedSaved = await repository.savedExamIds();
      final refreshed = await repository.savedExamModels();
      if (!mounted) return true;
      setState(() {
        saved
          ..clear()
          ..addAll(loadedSaved);
        if (wasSaved) {
          saved.remove(id);
        } else {
          saved.add(id);
        }
        savedExams = refreshed;
      });
    } catch (_) {
      // A escrita já foi concluída; uma leitura lenta não deve desfazer o
      // estado otimista nem mostrar uma falha falsa.
    }
    _savedMutationVersion++;
    return true;
  }

  void _openExam(Exam exam) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExamDetails(
          exam: exam,
          saved: saved.contains(exam.id),
          onSave: () => _toggleSave(exam.id),
          onSignIn: _openLogin,
          isDownloaded: localExams.any(
            (item) => item.id == exam.id && item.downloaded,
          ),
          onDownload: () => _downloadExam(exam),
        ),
      ),
    );
  }

  Future<bool> _downloadExam(Exam exam) async {
    try {
      final local = await DigitalExamService(client: Supabase.instance.client)
          .download(exam);
      await LocalExamStore().save(local);
      await _loadLocal();
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível baixar a prova. Tente novamente depois.',
            ),
          ),
        );
      }
      return false;
    }
  }

  void _continueAttempt(Exam exam) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuizPage(exam: exam, syncService: attemptSync),
      ),
    );
  }

  Future<void> _openLogin() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AuthPage(closeAfterAuth: true),
      ),
    );
    if (mounted) setState(() {});
  }

  void _openProfile() {
    _selectTab(4);
  }

  void _openLibrarySection(LibrarySection section) {
    setState(() => currentTab = 3);
    libraryKey.currentState?.scrollTo(section);
  }

  Future<void> _openSyncStatus() => showSyncStatusSheet(
    context: context,
    snapshot: SyncStatusSnapshot(
      pending: pendingAttempts,
      started: startedExams,
      completed: completedAttempts,
    ),
    attemptSync: attemptSync,
    onChanged: _reloadAttempts,
  );

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
    if (mounted) setState(() {});
  }

  Future<void> _removeDownloadedExam(LocalExam exam) async {
    await LocalExamStore().removeDownloaded(exam.id);
    _loadLocal();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 900;
      final pages = [
        HomeFeed(
          exams: exams,
          filters: homeFilters,
          startedExams: startedExams,
          loading: loading,
          error: loadError,
          onRetry: _loadContent,
          hasMore: catalogHasMore,
          loadingMore: loadingMoreExams,
          loadMoreError: loadMoreError,
          onLoadMore: _loadMoreExams,
          saved: saved,
          onSave: (id) => unawaited(_toggleSave(id)),
          onOpen: _openExam,
          onPublish: () => _selectTab(2),
          onContinue: _continueAttempt,
          onFiltersChanged: _setHomeFilters,
          onClearFilters: _clearHomeFilters,
          signedIn: Supabase.instance.client.auth.currentUser != null,
          onSignIn: _openLogin,
        ),
        SearchPage(onOpen: _openExam, onSignIn: _openLogin),
        const PublishPage(),
        LibraryPage(
          key: libraryKey,
          signedIn: Supabase.instance.client.auth.currentUser != null,
          exams: savedExams,
          localExams: localExams,
          localError: localError,
          onRetryLocal: _loadLocal,
          onRemoveDownload: _removeDownloadedExam,
          onExplore: () => _selectTab(1),
          onPublish: () => _selectTab(2),
          saved: saved,
          onOpen: _openExam,
          onSignIn: _openLogin,
          onSave: (id) => unawaited(_toggleSave(id)),
          pendingAttempts: pendingAttempts,
          startedExams: startedExams,
          onContinue: _continueAttempt,
          completedAttempts: completedAttempts,
          onPending: (item) async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PendingResultPage(
                  clientAttemptId: item.submission.clientAttemptId,
                  syncService: attemptSync,
                  onSignIn: _openLogin,
                ),
              ),
            );
            await _loadAttempts();
          },
          onResult: (result) => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => ResultPage(result: result)),
          ),
        ),
        ProfilePage(
          onSaved: () => _openLibrarySection(LibrarySection.saved),
          onOffline: () => _openLibrarySection(LibrarySection.offline),
          onSync: _openSyncStatus,
          onSignIn: _openLogin,
          onExplore: () => _selectTab(1),
          onSignOut: _signOut,
          signingOut: signingOut,
          stats: ProfileStats(
            started: startedExams.length,
            completed: completedAttempts.length,
            saved: saved.length,
            offline: localExams.length,
          ),
        ),
      ];

      return Scaffold(
        body: Row(
          children: [
            if (desktop)
              NavigationRail(
                key: const ValueKey('desktop-sidebar'),
                extended: constraints.maxWidth >= 1100,
                minExtendedWidth: 240,
                backgroundColor: Theme.of(context).colorScheme.surface,
                selectedIndex: currentTab,
                onDestinationSelected: _selectTab,
                labelType: constraints.maxWidth >= 1100
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 16, 26),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: BrandLockup(),
                    ),
                  ),
                ),
                trailing: constraints.maxWidth >= 1100
                    ? Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: SizedBox(
                              width: 208,
                              child: UserTile(
                                onLogin: _openLogin,
                                onAbout: () => showAppAboutDialog(context),
                                onSignOut: _signOut,
                                signingOut: signingOut,
                              ),
                            ),
                          ),
                        ),
                      )
                    : null,
                destinations: navRailDestinations,
              ),
            Expanded(
              child: Column(
                children: [
                  if (desktop)
                    DesktopTopBar(
                      onSearch: () => openGlobalSearch(
                        context,
                        _openExam,
                        onSignIn: _openLogin,
                      ),
                      onProfile: _openProfile,
                      signingOut: signingOut,
                    ),
                  Expanded(
                    child: IndexedStack(index: currentTab, children: pages),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: desktop
            ? null
            : NavigationBar(
                key: const ValueKey('mobile-navbar'),
                selectedIndex: currentTab,
                onDestinationSelected: _selectTab,
                destinations: navBarDestinations,
                height: 68,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                backgroundColor: EmeraldColors.surface,
                indicatorColor: EmeraldColors.surfaceHighlight,
              ),
      );
    },
  );
}
