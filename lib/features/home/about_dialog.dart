import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/widgets/brand.dart';

/// Abre o diálogo padrão de "Sobre" com a versão real do pacote instalado.
Future<void> showAppAboutDialog(BuildContext context) async {
  if (!context.mounted) return;
  final version = PackageInfo.fromPlatform()
      .then((package) => package.version)
      .catchError((_) => '—');
  await showDialog<void>(
    context: context,
    builder: (context) => FutureBuilder<String>(
      future: version,
      initialData: '—',
      builder: (context, snapshot) => AboutDialog(
        applicationName: 'Prova Social',
        applicationVersion: snapshot.data ?? '—',
        applicationIcon: const BrandMark(size: 48),
        applicationLegalese: '© ${DateTime.now().year} Prova Social',
      ),
    ),
  );
}
