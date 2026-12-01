import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../auth/auth_page.dart';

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
                _showAboutDialog(context);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'about', child: Text('Ajuda / sobre')),
              PopupMenuItem(value: 'logout', child: Text('Sair da conta')),
            ],
            child: CircleAvatar(
              radius: 18,
              backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                  ? NetworkImage(avatarUrl)
                  : null,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: avatarUrl == null || avatarUrl.isEmpty
                  ? Icon(
                      Icons.person_outline_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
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
    if (context.mounted) {
      // trigger rebuild
    }
  }

  void _openLogin(BuildContext context) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AuthPage()));
  }

  void _showAboutDialog(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'Prova Social',
      applicationVersion: '1.0.0',
      applicationIcon: const BrandMark(size: 48),
      applicationLegalese: '© 2024 Prova Social',
    );
  }
}

class RailItem extends StatelessWidget {
  const RailItem({
    required this.data,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final (IconData, IconData, String) data;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          selected: selected,
          selectedTileColor: EmeraldColors.surfaceHighlight,
          selectedColor: EmeraldColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          leading: Icon(
            selected ? data.$2 : data.$1,
            color: selected ? EmeraldColors.primary : EmeraldColors.textPrimary,
          ),
          title: Text(
            data.$3,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

class BottomNavBar extends StatelessWidget {
  const BottomNavBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });
  final List<(IconData, IconData, String)> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: EmeraldColors.backgroundSecondary.withValues(alpha: .96),
      border: const Border(top: BorderSide(color: EmeraldColors.border)),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .2),
          blurRadius: 18,
          offset: const Offset(0, -6),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: [
          for (var index = 0; index < destinations.length; index++)
            Expanded(
              child: BottomNavItem(
                item: destinations[index],
                selected: selectedIndex == index,
                onTap: () => onSelected(index),
              ),
            ),
        ],
      ),
    ),
  );
}

class BottomNavItem extends StatelessWidget {
  const BottomNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final (IconData, IconData, String) item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isPublish = item.$3 == 'Publicar';
    return Semantics(
      button: true,
      selected: selected,
      label: item.$3,
      child: Tooltip(
        message: item.$3,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: AppMotion.of(context, AppMotion.fast),
                  width: isPublish
                      ? 50
                      : selected
                      ? 60
                      : 48,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isPublish
                        ? EmeraldColors.primary
                        : selected
                        ? EmeraldColors.surfaceHighlight
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(isPublish ? 15 : 24),
                    border: selected && !isPublish
                        ? Border.all(
                            color: EmeraldColors.borderHighlight.withValues(
                              alpha: .8,
                            ),
                          )
                        : null,
                    boxShadow: isPublish
                        ? [
                            BoxShadow(
                              color: EmeraldColors.primaryGlow.withValues(
                                alpha: .24,
                              ),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    isPublish
                        ? Icons.add_rounded
                        : selected
                        ? item.$2
                        : item.$1,
                    color: isPublish
                        ? EmeraldColors.background
                        : selected
                        ? EmeraldColors.primary
                        : EmeraldColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.$3,
                  style: TextStyle(
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w600,
                    color: isPublish
                        ? EmeraldColors.background
                        : (selected
                              ? EmeraldColors.primary
                              : EmeraldColors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
