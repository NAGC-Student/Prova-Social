import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/widgets/brand.dart';
import 'home_common.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({
    required this.onLibrary,
    required this.onSignIn,
    required this.onSignOut,
    required this.signingOut,
    super.key,
  });

  final VoidCallback onLibrary;
  final VoidCallback onSignIn;
  final Future<void> Function() onSignOut;
  final bool signingOut;

  @override
  Widget build(BuildContext context) {
    final user = signingOut ? null : Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['display_name']?.toString().trim();
    final avatarUrl = user?.userMetadata?['avatar_url']?.toString().trim();
    return PageScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: Theme.of(context).colorScheme.primary
                    .withValues(alpha: .16),
                backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                    ? NetworkImage(avatarUrl)
                    : null,
                child: avatarUrl == null || avatarUrl.isEmpty
                    ? Icon(
                        Icons.person_outline_rounded,
                        size: 40,
                        color: Theme.of(context).colorScheme.primary,
                      )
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
                        'Entre para sincronizar favoritos e acessar em outros dispositivos.',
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
                  subtitle: 'Gerenciar favoritos locais e na nuvem',
                  onTap: onLibrary,
                ),
                ProfileAction(
                  icon: Icons.download_rounded,
                  title: 'Arquivos offline',
                  subtitle: 'Gerenciar provas baixadas para uso sem conexão',
                  onTap: onLibrary,
                ),
                if (user != null) ...[
                  ProfileAction(
                    icon: Icons.cloud_sync_rounded,
                    title: 'Sincronização',
                    subtitle: 'Gerenciar dados na nuvem',
                    onTap: onLibrary,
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
          const SizedBox(height: 24),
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
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'Prova Social',
                    applicationIcon: const BrandMark(size: 48),
                    applicationLegalese:
                        'Plataforma de estudos de provas e questões.',
                  ),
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
