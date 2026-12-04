import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/backend/attempt_sync_service.dart';
import '../../core/backend/local_exam_store.dart';
import '../../core/theme/app_theme.dart';
import 'publish_page.dart';
import 'publish_common.dart';

class JsonImportPage extends StatefulWidget {
  const JsonImportPage({super.key});

  @override
  State<JsonImportPage> createState() => _JsonImportPageState();
}

class _JsonImportPageState extends State<JsonImportPage> {
  bool picking = false;
  String? error;

  Future<void> pickJson() async {
    setState(() {
      picking = true;
      error = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final length = file.lengthSync() ?? await file.length();
      if (length != null && length > 4 * 1024 * 1024) {
        throw const FormatException('Limite: 4 MB.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 4 * 1024 * 1024) {
        throw const FormatException('Limite: 4 MB.');
      }
      final data = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(bytes)) as Map,
      );
      data['id'] = 'local-${AttemptSyncService.newClientAttemptId()}';
      data['pendingPublication'] = false;
      final exam = LocalExam.fromJson(data);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ImportReviewPage(
            title: exam.title,
            category: exam.category,
            source: exam.source,
            board: exam.board,
            institution: exam.institution,
            instance: exam.instance,
            sourceUrl: exam.sourceUrl,
            durationMinutes: exam.durationMinutes,
            year: exam.year,
            questions: exam.questions,
            localId: exam.id,
          ),
        ),
      );
    } on FormatException catch (e) {
      if (mounted) {
        setState(() => error = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Não foi possível importar. Escolha um arquivo exportado pelo Prova Social, de até 4 MB.',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Importar arquivo do Prova Social')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ImportSteps(current: 0),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Escolha uma prova exportada pelo Prova Social',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Selecione uma prova exportada pelo Prova Social. O arquivo deve ter até 4 MB.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Semantics(
                  button: true,
                  label: 'Selecionar arquivo',
                  child: InkWell(
                    onTap: picking ? null : pickJson,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 144),
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: AnimatedSwitcher(
                        duration: AppMotion.of(context, AppMotion.fast),
                        child: picking
                            ? const Column(
                                key: ValueKey('picking'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 12),
                                  Text('Lendo arquivo...'),
                                ],
                              )
                            : const Column(
                                key: ValueKey('ready'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.data_object_rounded,
                                    size: 40,
                                    color: EmeraldColors.primaryLight,
                                  ),
                                  SizedBox(height: 8),
                                  Text('Toque para selecionar o arquivo'),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
