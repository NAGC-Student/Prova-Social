import 'package:flutter/material.dart';

import '../../core/backend/media_rights_repository.dart';
import '../../core/theme/app_theme.dart';

/// Form to edit media rights (author, license, source URL).
/// Validates required fields and URL format.
class MediaRightsForm extends StatefulWidget {
  const MediaRightsForm({
    required this.initial,
    required this.onSaved,
    this.readOnly = false,
    super.key,
  });

  final MediaRights initial;
  final ValueChanged<MediaRights> onSaved;
  final bool readOnly;

  @override
  State<MediaRightsForm> createState() => MediaRightsFormState();
}

class MediaRightsFormState extends State<MediaRightsForm> {
  late final _authorController = TextEditingController(
    text: widget.initial.authorName,
  );
  late final _licenseController = TextEditingController(
    text: widget.initial.license,
  );
  late final _sourceController = TextEditingController(
    text: widget.initial.sourceUrl,
  );

  String? _licenseError;
  String? _sourceError;
  bool _dirty = false;

  @override
  void dispose() {
    _authorController.dispose();
    _licenseController.dispose();
    _sourceController.dispose();
    super.dispose();
  }

  void _validate() {
    setState(() {
      _licenseError = _licenseController.text.trim().isEmpty
          ? 'Informe a licença (ex.: CC BY 4.0, domínio público).'
          : null;
      _sourceError = _sourceController.text.trim().isEmpty
          ? 'Informe a URL de origem.'
          : (!_isValidUrl(_sourceController.text.trim())
                ? 'URL inválida (use https://...).'
                : null);
    });
  }

  bool _isValidUrl(String value) =>
      Uri.tryParse(value)?.hasScheme == true &&
      Uri.tryParse(value)?.scheme == 'https';

  void _save() {
    _validate();
    if (_licenseError != null || _sourceError != null) return;
    widget.onSaved(
      MediaRights(
        authorName: _authorController.text.trim().isEmpty
            ? null
            : _authorController.text.trim(),
        license: _licenseController.text.trim(),
        sourceUrl: _sourceController.text.trim(),
      ),
    );
  }

  /// Public method to trigger save (used by parent widgets and tests).
  void save() => _save();

  Widget _hint() => const Padding(
    padding: EdgeInsets.only(top: AppSpacing.sm),
    child: Text(
      'Campos marcados com * são obrigatórios para publicar a imagem.',
      style: TextStyle(fontSize: AppTypography.small),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        controller: _authorController,
        readOnly: widget.readOnly,
        maxLength: 200,
        decoration: const InputDecoration(
          labelText: 'Autoria (opcional)',
          hintText: 'Nome do autor ou instituição',
        ),
        onChanged: (_) => setState(() => _dirty = true),
      ),
      const SizedBox(height: AppSpacing.md),
      TextFormField(
        controller: _licenseController,
        readOnly: widget.readOnly,
        maxLength: 100,
        decoration: InputDecoration(
          labelText: 'Licença *',
          hintText: 'Ex.: CC BY 4.0, CC0, domínio público',
          errorText: _licenseError,
        ),
        onChanged: (_) => setState(() => _dirty = true),
      ),
      const SizedBox(height: AppSpacing.md),
      TextFormField(
        controller: _sourceController,
        readOnly: widget.readOnly,
        maxLength: 500,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(
          labelText: 'URL de origem *',
          hintText: 'https://exemplo.com/imagem',
          errorText: _sourceError,
        ),
        onChanged: (_) => setState(() => _dirty = true),
      ),
      (!_dirty && !widget.readOnly) ? _hint() : const SizedBox.shrink(),
    ],
  );
}
