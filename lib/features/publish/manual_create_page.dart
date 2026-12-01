import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'publish_page.dart';
import 'publish_common.dart';

class ManualCreatePage extends StatefulWidget {
  const ManualCreatePage({super.key});

  @override
  State<ManualCreatePage> createState() => _ManualCreatePageState();
}

class _ManualCreatePageState extends State<ManualCreatePage> {
  final titleController = TextEditingController();
  final categoryController = TextEditingController();
  final sourceController = TextEditingController();
  final durationController = TextEditingController(text: '0');
  bool busy = false;
  String? error;

  Future<void> _continue() async {
    if (titleController.text.trim().isEmpty ||
        categoryController.text.trim().isEmpty ||
        sourceController.text.trim().isEmpty) {
      setState(() => error = 'Preencha título, categoria e origem.');
      return;
    }
    final duration = int.tryParse(durationController.text.trim()) ?? 0;
    setState(() => busy = true);
    try {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ImportReviewPage(
            title: titleController.text.trim(),
            category: categoryController.text.trim(),
            source: sourceController.text.trim(),
            durationMinutes: duration,
            questions: [],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    titleController.dispose();
    categoryController.dispose();
    sourceController.dispose();
    durationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Criar manualmente')),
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
                  'Informações básicas',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Preencha os dados da prova. As questões serão adicionadas na próxima etapa.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(
                    labelText: 'Título da prova',
                    hintText: 'Ex: Concurso TRF 5ª Região 2023',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: categoryController,
                  decoration: const InputDecoration(
                    labelText: 'Categoria / Disciplina',
                    hintText: 'Ex: Direito Administrativo',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: sourceController,
                  decoration: const InputDecoration(
                    labelText: 'Origem (Banca / Instituição)',
                    hintText: 'Ex: Cebraspe, FGV, Vunesp...',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: durationController,
                  decoration: const InputDecoration(
                    labelText: 'Duração estimada (minutos)',
                    hintText: 'Ex: 120',
                  ),
                  keyboardType: TextInputType.number,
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
                const SizedBox(height: AppSpacing.xl),
                FilledButton.icon(
                  onPressed: busy ? null : _continue,
                  icon: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward_rounded),
                  label: Text(busy ? 'Avançar...' : 'Continuar para questões'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
