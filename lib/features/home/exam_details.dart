import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/widgets/brand.dart';
import '../../core/widgets/source_badge.dart';
import '../../core/navigation/share_link_service.dart';
import '../../domain/models/exam.dart';
import '../quiz/quiz_page.dart';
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
  final VoidCallback? onSave;
  final Future<void> Function()? onSignIn;
  final bool isDownloaded;
  final Future<bool> Function()? onDownload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                    builder: (_) => QuizPage(exam: exam, onSignIn: onSignIn),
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
                    OutlinedButton.icon(
                      onPressed: onSave,
                      icon: Icon(
                        saved
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                      ),
                      label: Text(
                        saved ? 'Salva na biblioteca' : 'Salvar na biblioteca',
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 22),
            const SectionTitle('Sobre'),
            const SizedBox(height: 10),
            Text(
              exam.description,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 26),
            const SectionTitle('Origem'),
            const SizedBox(height: 10),
            Text(exam.author, style: TextStyle(color: scheme.onSurfaceVariant)),
            if (exam.safeSourceUrl case final sourceUrl?) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () =>
                    launchUrl(sourceUrl, mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Abrir fonte'),
              ),
            ],
          ],
        ),
      ),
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
