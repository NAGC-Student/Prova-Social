import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';

const _navIcons = [
  (Icons.home_outlined, Icons.home_rounded),
  (Icons.search_rounded, Icons.search_rounded),
  (Icons.add_box_outlined, Icons.add_box_rounded),
  (Icons.bookmarks_outlined, Icons.bookmarks_rounded),
  (Icons.person_outline_rounded, Icons.person_rounded),
];

const _navLabels = ['Início', 'Explorar', 'Publicar', 'Biblioteca', 'Perfil'];

final navBarDestinations = List.generate(
  _navIcons.length,
  (i) => NavigationDestination(
    icon: Icon(_navIcons[i].$1),
    selectedIcon: Icon(_navIcons[i].$2),
    label: _navLabels[i],
  ),
);

final navRailDestinations = List.generate(
  _navIcons.length,
  (i) => NavigationRailDestination(
    icon: Icon(_navIcons[i].$1),
    selectedIcon: Icon(_navIcons[i].$2),
    label: Text(_navLabels[i]),
  ),
);

// Deprecated: kept for backward compatibility during migration
@Deprecated('Use navBarDestinations or navRailDestinations')
final destinations = navBarDestinations;

class OfflineDownloadButton extends StatefulWidget {
  const OfflineDownloadButton({
    super.key,
    required this.downloaded,
    this.onDownload,
  });
  final bool downloaded;
  final Future<bool> Function()? onDownload;

  @override
  State<OfflineDownloadButton> createState() => _OfflineDownloadButtonState();
}

class _OfflineDownloadButtonState extends State<OfflineDownloadButton> {
  late bool downloaded = widget.downloaded;
  bool busy = false;

  Future<void> _download() async {
    if (busy || downloaded || widget.onDownload == null) return;
    setState(() => busy = true);
    final success = await widget.onDownload!();
    if (mounted) {
      setState(() {
        busy = false;
        downloaded = success;
      });
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: busy || downloaded ? null : _download,
    icon: busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            downloaded ? Icons.download_done_rounded : Icons.download_rounded,
          ),
    label: Text(
      busy
          ? 'Baixando prova…'
          : downloaded
          ? 'Disponível sem internet'
          : 'Baixar',
    ),
  );
}

class PageScroll extends StatelessWidget {
  const PageScroll({
    super.key,
    required this.child,
    this.maxWidth = 1200,
    this.controller,
  });
  final Widget child;
  final double maxWidth;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return SingleChildScrollView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 24,
        compact ? 20 : 28,
        compact ? 16 : 24,
        32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.actionLabel, this.onAction});
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 440;
      final heading = Row(
        children: [
          Container(
            width: 4,
            height: compact ? 28 : 32,
            decoration: BoxDecoration(
              color: EmeraldColors.primary,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: EmeraldColors.primaryGlow.withValues(alpha: .24),
                  blurRadius: 10,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontSize: compact
                    ? AppTypography.title
                    : AppTypography.headline,
              ),
            ),
          ),
          if (!compact && actionLabel != null && onAction != null)
            TextButton.icon(
              onPressed: onAction,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 17),
              label: Text(actionLabel!),
              style: TextButton.styleFrom(
                foregroundColor: EmeraldColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
            ),
        ],
      );
      if (!compact || actionLabel == null || onAction == null) return heading;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: EmeraldColors.primary,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(actionLabel!),
            ),
          ),
        ],
      );
    },
  );
}

class Meta extends StatelessWidget {
  const Meta(this.icon, this.text, {super.key});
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
      Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ],
  );
}

class UserTile extends StatelessWidget {
  const UserTile({
    required this.onLogin,
    required this.onAbout,
    required this.onSignOut,
    required this.signingOut,
    super.key,
  });
  final VoidCallback onLogin;
  final VoidCallback onAbout;
  final Future<void> Function() onSignOut;
  final bool signingOut;

  @override
  Widget build(BuildContext context) {
    final user = signingOut ? null : Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['display_name']?.toString().trim();
    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: Theme.of(context).colorScheme.primary
              .withValues(alpha: .16),
          child: Icon(
            Icons.person_outline_rounded,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            user == null
                ? 'Visitante'
                : (name == null || name.isEmpty ? 'Minha conta' : name),
            style: const TextStyle(fontWeight: FontWeight.w700),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Mais opções',
          onSelected: (value) async {
            if (value == 'logout') await onSignOut();
            if (value == 'login') onLogin();
            if (value == 'about') onAbout();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'about', child: Text('Ajuda / sobre')),
            PopupMenuItem(
              value: user == null ? 'login' : 'logout',
              child: Text(user == null ? 'Entrar' : 'Sair da conta'),
            ),
          ],
        ),
      ],
    );
  }
}
