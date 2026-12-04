import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/widgets/profile_avatar.dart';
import '../auth/auth_page.dart';
import 'about_dialog.dart';

class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar({
    required this.onSearch,
    required this.onProfile,
    required this.signingOut,
    super.key,
  });
  final VoidCallback onSearch, onProfile;
  final bool signingOut;

  @override
  Widget build(BuildContext context) => Container(
    height: 72,
    padding: const EdgeInsets.symmetric(horizontal: 28),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: Theme.of(context).colorScheme.outline),
      ),
    ),
    child: Row(
      children: [
        Expanded(child: SearchBox(onTap: onSearch)),
        const SizedBox(width: 24),
        HeaderActions(onProfile: onProfile, signingOut: signingOut),
      ],
    ),
  );
}

class SearchBox extends StatelessWidget {
  const SearchBox({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.search_rounded),
            const SizedBox(width: 12),
            Text(
              'Buscar provas, bancas, assuntos...',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class HeaderActions extends StatelessWidget {
  const HeaderActions({
    super.key,
    required this.onProfile,
    required this.signingOut,
  });
  final VoidCallback onProfile;
  final bool signingOut;

  @override
  Widget build(BuildContext context) {
    final user = signingOut ? null : Supabase.instance.client.auth.currentUser;
    final avatarUrl = user?.userMetadata?['avatar_url']?.toString().trim();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (user != null)
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (value) {
              if (value == 'logout') {
                _signOut(context);
              } else if (value == 'about') {
                showAppAboutDialog(context);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'about', child: Text('Ajuda / sobre')),
              PopupMenuItem(value: 'logout', child: Text('Sair da conta')),
            ],
            child: ProfileAvatar(
              radius: 18,
              image: avatarUrl != null && avatarUrl.isNotEmpty
                  ? NetworkImage(avatarUrl)
                  : null,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            ),
          )
        else
          TextButton.icon(
            onPressed: () => _openLogin(context),
            icon: const Icon(Icons.login_rounded, size: 20),
            label: const Text('Entrar'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
      ],
    );
  }

  void _signOut(BuildContext context) async {
    await Supabase.instance.client.auth.signOut();
  }

  void _openLogin(BuildContext context) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AuthPage()));
  }
}
