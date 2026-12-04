import 'package:flutter/material.dart';

import '../../core/backend/community_repository.dart';
import '../../core/theme/app_theme.dart';

/// Communities surface (ADR-0010): list, create, join and leave. The store is
/// injected so the page can be tested without Supabase.
class CommunitiesPage extends StatefulWidget {
  const CommunitiesPage({
    required this.store,
    required this.isSignedIn,
    required this.onSignIn,
    super.key,
  });

  final CommunityStore store;
  final bool isSignedIn;
  final VoidCallback onSignIn;

  @override
  State<CommunitiesPage> createState() => _CommunitiesPageState();
}

class _CommunitiesPageState extends State<CommunitiesPage> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Community> _communities = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final communities = await widget.store.list();
      if (!mounted) return;
      setState(() {
        _communities = communities;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível carregar as comunidades.';
        _loading = false;
      });
    }
  }

  Future<void> _toggleMembership(Community community) async {
    if (_busy) return;
    if (!widget.isSignedIn) {
      widget.onSignIn();
      return;
    }
    setState(() => _busy = true);
    try {
      if (community.isMember) {
        await widget.store.leave(community.id);
      } else {
        await widget.store.join(community.id);
      }
      await _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível atualizar sua participação.'),
        ),
      );
    }
  }

  Future<void> _create() async {
    if (!widget.isSignedIn) {
      widget.onSignIn();
      return;
    }
    final controller = TextEditingController();
    final descriptionController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nova comunidade'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Nome'),
              onSubmitted: (value) => Navigator.pop(context, value),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: descriptionController,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'Descrição'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Criar'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await widget.store.create(
        name: name.trim(),
        description: descriptionController.text,
      );
      await _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível criar a comunidade.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Comunidades'),
      actions: [
        IconButton(
          tooltip: 'Nova comunidade',
          onPressed: _busy ? null : _create,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? _ErrorState(message: _error!, onRetry: _load)
        : _communities.isEmpty
        ? _EmptyState(isSignedIn: widget.isSignedIn, onCreate: _create)
        : ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.lg),
            itemCount: _communities.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              final community = _communities[index];
              return Card(
                child: ListTile(
                  title: Text(community.name),
                  subtitle: Text(
                    '${communityStatusLabel(community.status)} · '
                    '${community.memberCount} '
                    '${community.memberCount == 1 ? 'membro' : 'membros'}',
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: _busy
                        ? null
                        : () => _toggleMembership(community),
                    child: Text(community.isMember ? 'Sair' : 'Entrar'),
                  ),
                ),
              );
            },
          ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.isSignedIn, required this.onCreate});

  final bool isSignedIn;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.groups_rounded,
            size: 48,
            color: EmeraldColors.textMuted,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Nenhuma comunidade ainda',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            isSignedIn
                ? 'Crie a primeira comunidade em torno de um assunto, prova ou questão.'
                : 'Entre na sua conta para criar e participar de comunidades.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Criar comunidade'),
          ),
        ],
      ),
    ),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 48,
            color: EmeraldColors.warning,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar novamente'),
          ),
        ],
      ),
    ),
  );
}
