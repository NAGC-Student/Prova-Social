import 'package:flutter/material.dart';

import '../../core/backend/focus_timer_settings.dart';
import '../../core/theme/app_theme.dart';

/// Corpo reutilizável de configuração do tempo do Modo Foco.
///
/// Usado tanto pelo editor em folha (dentro do Focus Mode) quanto pela
/// configuração pré-prova ([FocusSetupPage]).
class FocusTimerFields extends StatelessWidget {
  const FocusTimerFields({
    required this.settings,
    required this.onChanged,
    super.key,
  });

  final FocusTimerSettings settings;
  final ValueChanged<FocusTimerSettings> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Tempo da prova', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: AppSpacing.sm),
      Text(
        'Escolha um tempo total ou por questão. Essa configuração será usada nas próximas provas.',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: AppSpacing.lg),
      SegmentedButton<FocusTimeLimit>(
        segments: const [
          ButtonSegment(
            value: FocusTimeLimit.none,
            label: Text('Livre'),
            icon: Icon(Icons.schedule_rounded),
          ),
          ButtonSegment(
            value: FocusTimeLimit.total,
            label: Text('Prova'),
            icon: Icon(Icons.hourglass_bottom_rounded),
          ),
          ButtonSegment(
            value: FocusTimeLimit.perQuestion,
            label: Text('Questão'),
            icon: Icon(Icons.timer_rounded),
          ),
        ],
        selected: {settings.limit},
        onSelectionChanged: (selection) =>
            onChanged(settings.copyWith(limit: selection.first)),
      ),
      const SizedBox(height: AppSpacing.lg),
      _TimeStepper(
        label: 'Tempo total da prova',
        value: settings.totalMinutes,
        unit: 'min',
        min: FocusTimerSettings.minTotalMinutes,
        max: FocusTimerSettings.maxTotalMinutes,
        step: FocusTimerSettings.totalMinutesStep,
        enabled: settings.limit == FocusTimeLimit.total,
        onChanged: (minutes) =>
            onChanged(settings.copyWith(totalMinutes: minutes)),
      ),
      _TimeStepper(
        label: 'Tempo por questão',
        value: settings.questionSeconds,
        unit: 's',
        min: FocusTimerSettings.minQuestionSeconds,
        max: FocusTimerSettings.maxQuestionSeconds,
        step: FocusTimerSettings.questionSecondsStep,
        enabled: settings.limit == FocusTimeLimit.perQuestion,
        onChanged: (seconds) =>
            onChanged(settings.copyWith(questionSeconds: seconds)),
      ),
      const SizedBox(height: AppSpacing.lg),
      SwitchListTile(
        title: const Text('Mostrar cronômetro'),
        subtitle: const Text('Ocultar ou revelar o cronômetro durante a prova'),
        value: settings.timerVisible,
        onChanged: (visible) =>
            onChanged(settings.copyWith(timerVisible: visible)),
      ),
    ],
  );
}

/// Editor em folha usado dentro do Focus Mode. Salva a preferência e devolve o
/// valor escolhido ao fechar.
class FocusTimerEditor extends StatefulWidget {
  const FocusTimerEditor({required this.settings, super.key});
  final FocusTimerSettings settings;

  @override
  State<FocusTimerEditor> createState() => _FocusTimerEditorState();
}

class _FocusTimerEditorState extends State<FocusTimerEditor> {
  late var settings = widget.settings;
  bool saving = false;

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      await settings.save();
      if (!mounted) return;
      Navigator.pop(context, settings);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível guardar essa configuração. Tente novamente.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FocusTimerFields(
            settings: settings,
            onChanged: (value) => setState(() => settings = value),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: saving ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(saving ? 'Salvando' : 'Salvar tempo'),
          ),
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    ),
  );
}

class _TimeStepper extends StatelessWidget {
  const _TimeStepper({
    required this.label,
    required this.value,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.enabled,
    required this.onChanged,
  });
  final String label;
  final int value;
  final String unit;
  final int min;
  final int max;
  final int step;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: enabled ? 1 : .45,
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          tooltip: 'Diminuir $label',
          onPressed: enabled && value > min
              ? () => onChanged((value - step).clamp(min, max))
              : null,
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        SizedBox(
          width: 72,
          child: Semantics(
            liveRegion: true,
            label: '$label: $value $unit',
            child: Text(
              '$value $unit',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Aumentar $label',
          onPressed: enabled && value < max
              ? () => onChanged((value + step).clamp(min, max))
              : null,
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ],
    ),
  );
}
