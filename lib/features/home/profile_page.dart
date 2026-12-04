import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/profile_avatar.dart';
import 'about_dialog.dart';
import 'home_common.dart';

class ProfileStats {
  const ProfileStats({
    this.started = 0,
    this.completed = 0,
    this.saved = 0,
    this.offline = 0,
  });

  final int started;
  final int completed;
  final int saved;
  final int offline;
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({
    required this.onSaved,
    required this.onOffline,
    required this.onSync,
    required this.onSignIn,
    this.onExplore,
    required this.onSignOut,
    required this.signingOut,
    this.stats = const ProfileStats(),
    super.key,
  });

  final VoidCallback onSaved;
  final VoidCallback onOffline;
  final VoidCallback onSync;
  final VoidCallback onSignIn;
  final VoidCallback? onExplore;
  final Future<void> Function() onSignOut;
  final bool signingOut;
  final ProfileStats stats;

  @override
  Widget build(BuildContext context) {
    final user = signingOut ? null : Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['display_name']?.toString().trim();
    final avatarUrl = user?.userMetadata?['avatar_url']?.toString().trim();
    final hasStudyActivity =
        stats.started > 0 ||
        stats.completed > 0 ||
        stats.saved > 0 ||
        stats.offline > 0;
    return PageScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProfileAvatar(
                radius: 40,
                backgroundColor: Theme.of(context).colorScheme.primary
                    .withValues(alpha: .16),
                image: avatarUrl != null && avatarUrl.isNotEmpty
                    ? NetworkImage(avatarUrl)
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user == null
                          ? 'Visitante'
                          : (name == null || name.isEmpty
                                ? 'Minha conta'
                                : name),
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    if (user == null)
                      Text(
                        'Entre para acessar seus favoritos e continuar em outros dispositivos.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (user == null) ...[
            FilledButton.icon(
              onPressed: onSignIn,
              icon: const Icon(Icons.login_rounded),
              label: const Text('Entrar'),
            ),
            const SizedBox(height: 24),
          ],
          Card(
            elevation: 1,
            child: Column(
              children: [
                ProfileAction(
                  icon: Icons.bookmarks_rounded,
                  title: 'Provas salvas',
                  subtitle: 'Provas favoritas na sua conta',
                  onTap: onSaved,
                ),
                ProfileAction(
                  icon: Icons.download_rounded,
                  title: 'Provas baixadas',
                  subtitle: 'Prontas para estudar sem internet',
                  onTap: onOffline,
                ),
                if (user != null) ...[
                  ProfileAction(
                    icon: Icons.cloud_sync_rounded,
                    title: 'Atualizar meus dados',
                    subtitle: 'Confira provas e respostas pendentes',
                    onTap: onSync,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (user != null) ...[
            Card(
              elevation: 1,
              child: ListTile(
                leading: const Icon(Icons.logout_rounded),
                title: const Text('Sair da conta'),
                subtitle: const Text('Finalizar sessão atual'),
                trailing: signingOut
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right_rounded),
                onTap: signingOut ? null : onSignOut,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (hasStudyActivity)
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Meu resumo',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.sm,
                      children: [
                        _StatChip(label: 'Em andamento', value: stats.started),
                        _StatChip(label: 'Concluídas', value: stats.completed),
                        _StatChip(label: 'Salvas', value: stats.saved),
                        _StatChip(label: 'Sem internet', value: stats.offline),
                      ],
                    ),
                  ],
                ),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Seu resumo começa quando você estudar.',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Encontre uma prova e comece a praticar.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.tonalIcon(
                      onPressed: onExplore,
                      icon: const Icon(Icons.search_rounded),
                      label: const Text('Encontrar uma prova'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Ajuda / sobre',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ProfileAction(
                  icon: Icons.info_outline_rounded,
                  title: 'Sobre o Prova Social',
                  subtitle: 'Informações sobre o aplicativo',
                  onTap: () => showAppAboutDialog(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileAction extends StatelessWidget {
  const ProfileAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '$value',
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
      const SizedBox(width: AppSpacing.xs),
      Flexible(
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    ],
  );
}
