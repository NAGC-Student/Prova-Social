import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/source_badge.dart';
import '../../core/navigation/share_link_service.dart';
import '../../core/backend/question_discussion_repository.dart';
import '../../domain/models/exam.dart';
import '../quiz/focus_setup_page.dart';
import 'home_common.dart';

class ExamDetails extends StatelessWidget {
  const ExamDetails({
    required this.exam,
    this.saved = false,
    this.onSave,
    this.onSignIn,
    this.isDownloaded = false,
    this.onDownload,
    super.key,
  });

  final Exam exam;
  final bool saved;
  final Future<bool> Function()? onSave;
  final Future<void> Function()? onSignIn;
  final bool isDownloaded;
  final Future<bool> Function()? onDownload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final description = exam.description.trim();
    final uploader = exam.uploaderName?.trim();
    final secondaryAuthor =
        uploader != null &&
            uploader.isNotEmpty &&
            uploader != exam.author.trim()
        ? uploader
        : null;
    final sourceUrl = exam.safeSourceUrl;
    final showUnverifiedWarning =
        exam.sourceType == ExamSourceType.unverified && sourceUrl == null;
    final showOrigin =
        secondaryAuthor != null || sourceUrl != null || showUnverifiedWarning;
    final showDetails = description.isNotEmpty || showOrigin;
    return Scaffold(
      appBar: AppBar(
        title: MediaQuery.sizeOf(context).width < 400
            ? const BrandLockup(compact: true)
            : const BrandLockup(),
        actions: [
          if (!exam.isLocal)
            IconButton(
              tooltip: 'Copiar link da prova',
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: ShareLinkService.exam(exam.id).toString(),
                  ),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link da prova copiado.')),
                  );
                }
              },
              icon: const Icon(Icons.ios_share_rounded),
            ),
        ],
      ),
      body: PageScroll(
        maxWidth: 820,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SourceBadge(sourceType: exam.sourceType),
            const SizedBox(height: 22),
            Text(
              exam.category.toUpperCase(),
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 8),
            Text(exam.title, style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 10),
            Text(exam.author, style: TextStyle(color: scheme.onSurfaceVariant)),
            if (exam.board != null ||
                exam.institution != null ||
                exam.instance != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  if (exam.board case final board?)
                    _Meta(Icons.account_balance_outlined, board),
                  if (exam.institution case final institution?)
                    _Meta(Icons.school_outlined, institution),
                  if (exam.instance case final instance?)
                    _Meta(Icons.description_outlined, instance),
                ],
              ),
            ],
            const SizedBox(height: 26),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _Meta(Icons.quiz_outlined, '${exam.questions.length} questões'),
                _Meta(
                  Icons.schedule_rounded,
                  '${exam.durationMinutes} minutos',
                ),
                if (exam.year case final year?)
                  _Meta(Icons.event_outlined, '$year'),
                if (!exam.isLocal && exam.attempts > 0)
                  _Meta(
                    Icons.people_outline_rounded,
                    '${exam.attempts} realizações',
                  ),
              ],
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        FocusSetupPage(exam: exam, onSignIn: onSignIn),
                  ),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Começar prova'),
              ),
            ),
            const SizedBox(height: 10),
            if (!exam.isLocal)
              SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OfflineDownloadButton(
                      downloaded: isDownloaded,
                      onDownload: onDownload,
                    ),
                    const SizedBox(height: 8),
                    _SaveButton(saved: saved, onSave: onSave),
                    const SizedBox(height: 8),
                    _FollowExamButton(examId: exam.id, onSignIn: onSignIn),
                  ],
                ),
              ),
            const SizedBox(height: 32),
            if (showDetails) ...[
              const Divider(),
              const SizedBox(height: 22),
              if (description.isNotEmpty) ...[
                const SectionTitle('Sobre'),
                const SizedBox(height: 10),
                Text(
                  description,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
              if (showOrigin) ...[
                if (description.isNotEmpty) const SizedBox(height: 26),
                const SectionTitle('Origem'),
                const SizedBox(height: 10),
                if (secondaryAuthor != null)
                  Text(
                    'Enviado por $secondaryAuthor.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                if (sourceUrl != null) ...[
                  if (secondaryAuthor != null) const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => launchUrl(
                      sourceUrl,
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Abrir fonte'),
                  ),
                ],
                if (showUnverifiedWarning) ...[
                  if (secondaryAuthor != null || sourceUrl != null)
                    const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: EmeraldColors.warning,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Fonte não verificada. Confira o material antes de estudar.',
                          style: TextStyle(color: EmeraldColors.warning),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SaveButton extends StatefulWidget {
  const _SaveButton({required this.saved, required this.onSave});

  final bool saved;
  final Future<bool> Function()? onSave;

  @override
  State<_SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<_SaveButton> {
  late bool _saved = widget.saved;
  bool _busy = false;

  @override
  void didUpdateWidget(covariant _SaveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy && oldWidget.saved != widget.saved) {
      _saved = widget.saved;
    }
  }

  Future<void> _toggle() async {
    final onSave = widget.onSave;
    if (onSave == null || _busy) return;
    final next = !_saved;
    setState(() {
      _saved = next;
      _busy = true;
    });
    var success = false;
    try {
      success = await onSave();
    } catch (_) {
      success = false;
    } finally {
      if (mounted) {
        setState(() {
          if (!success) _saved = !next;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: widget.onSave == null || _busy ? null : _toggle,
    icon: Icon(_saved ? Icons.favorite_rounded : Icons.favorite_border_rounded),
    label: Text(_saved ? 'Salva na biblioteca' : 'Salvar na biblioteca'),
  );
}

class _FollowExamButton extends StatefulWidget {
  const _FollowExamButton({
    required this.examId,
    required this.onSignIn,
    // ignore: unused_element_parameter
    this.repository,
  });

  final String examId;
  final Future<void> Function()? onSignIn;
  // ignore: unused_element_parameter
  final QuestionDiscussionRepository? repository;

  @override
  State<_FollowExamButton> createState() => _FollowExamButtonState();
}

class _FollowExamButtonState extends State<_FollowExamButton> {
  late final QuestionDiscussionRepository? _repository;
  bool _loading = true;
  bool _busy = false;
  bool _following = false;
  bool _repositoryError = false;

  @override
  void initState() {
    super.initState();
    try {
      _repository = widget.repository ?? QuestionDiscussionRepository();
      _load();
    } catch (_) {
      _repositoryError = true;
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _load() async {
    if (_repository == null) {
      if (!mounted) return;
      setState(() => _loading = false);
      return;
    }
    try {
      final status = await _repository.examFollow(widget.examId);
      if (!mounted) return;
      setState(() {
        _following = status?.isFollowing ?? false;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    if (_busy || _repository == null) return;
    if (Supabase.instance.client.auth.currentUser == null) {
      await widget.onSignIn?.call();
      if (!mounted || Supabase.instance.client.auth.currentUser == null) {
        return;
      }
    }
    setState(() {
      _busy = true;
    });
    try {
      await _repository.setExamFollow(widget.examId, follow: !_following);
      if (!mounted) return;
      setState(() => _following = !_following);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível atualizar.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_repositoryError) {
      return const SizedBox.shrink();
    }
    if (_loading) {
      return OutlinedButton.icon(
        onPressed: null,
        icon: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        label: const Text('Carregando...'),
      );
    }
    if (_repository == null) {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      onPressed: _busy ? null : _toggle,
      icon: Icon(
        _following
            ? Icons.notifications_active_rounded
            : Icons.notifications_none_rounded,
      ),
      label: Text(_following ? 'Seguindo prova' : 'Seguir prova'),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icon,
        size: 18,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 7),
      Flexible(
        child: Text(
          text,
          softWrap: true,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );
}
