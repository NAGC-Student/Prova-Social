import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../auth/auth_page.dart';
import '../home/home_page.dart';
import 'onboarding_illustrations.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({this.onFinish, super.key});

  /// Quando informado, substitui a navegação padrão (usado em testes).
  final Future<void> Function({required bool login})? onFinish;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final controller = PageController();
  var page = 0;

  static const slides = [
    OnboardingSlide(
      visual: OnboardingVisual.search,
      title: 'Encontre ou importe uma prova',
      body:
          'Encontre provas por concurso, banca ou matéria — ou traga seu PDF. '
          'Confira a origem antes de começar.',
      chips: ['Buscar', 'Importar', 'Ver a fonte'],
    ),
    OnboardingSlide(
      visual: OnboardingVisual.focusMode,
      title: 'Resolva sem distrações',
      body: 'Acompanhe o tempo e avance no seu ritmo. Depois, retome de onde parou.',
      chips: ['Questões', 'tempo', 'seu progresso'],
    ),
    OnboardingSlide(
      visual: OnboardingVisual.review,
      title: 'Entenda seus erros',
      body: 'Veja seus acertos, erros e quais questões ainda pode revisar.',
      chips: ['Resultado', 'revisão', 'por matéria'],
    ),
    OnboardingSlide(
      visual: OnboardingVisual.wrongExam,
      title: 'Refaça as questões que errou',
      body: 'Depois de revisar, tente de novo e acompanhe seu progresso.',
      chips: ['Refazer', 'acompanhar progresso'],
    ),
  ];

  Future<void> _finish({required bool login}) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('onboarding_complete', true);
    } catch (error, stackTrace) {
      debugPrint(
        '[ONBOARDING_STATE] não foi possível salvar: ${error.runtimeType}',
      );
      debugPrint('[ONBOARDING_STATE] stack: $stackTrace');
    }
    if (!mounted) return;
    final onFinish = widget.onFinish;
    if (onFinish != null) {
      await onFinish(login: login);
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            login ? const AuthPage(closeAfterAuth: true) : const HomePage(),
      ),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontalInset = width >= 960 ? AppSpacing.lg : AppSpacing.md;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              compactBrand: width < 600,
              horizontalInset: horizontalInset,
              onSkip: () => _finish(login: false),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: PageView.builder(
                    controller: controller,
                    itemCount: slides.length,
                    onPageChanged: (value) => setState(() => page = value),
                    itemBuilder: (context, index) =>
                        _OnboardingSlide(data: slides[index]),
                  ),
                ),
              ),
            ),
            _BottomBar(
              page: page,
              count: slides.length,
              onGoToPage: _goToPage,
              onFinish: _finish,
            ),
          ],
        ),
      ),
    );
  }

  void _goToPage(int target) {
    final boundedTarget = target.clamp(0, slides.length - 1).toInt();
    if (!controller.hasClients) {
      setState(() => page = boundedTarget);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controller.hasClients) {
          controller.jumpToPage(boundedTarget);
        }
      });
      return;
    }
    controller.animateToPage(
      boundedTarget,
      duration: AppMotion.of(context, AppMotion.normal),
      curve: Curves.easeOutCubic,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.compactBrand,
    required this.horizontalInset,
    required this.onSkip,
  });

  final bool compactBrand;
  final double horizontalInset;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 960),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalInset,
          AppSpacing.sm,
          AppSpacing.sm,
          0,
        ),
        child: Row(
          children: [
            BrandLockup(compact: compactBrand),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Tooltip(
                  message: 'Pular a introdução e ir para o app',
                  child: TextButton(
                    onPressed: onSkip,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('Pular introdução'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.page,
    required this.count,
    required this.onGoToPage,
    required this.onFinish,
  });

  final int page;
  final int count;
  final ValueChanged<int> onGoToPage;
  final Future<void> Function({required bool login}) onFinish;

  @override
  Widget build(BuildContext context) {
    final last = page == count - 1;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var index = 0; index < count; index++)
                    _PageIndicator(
                      index: index,
                      count: count,
                      selected: index == page,
                      onTap: () => onGoToPage(index),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (page == 0)
                FilledButton(
                  onPressed: () => onGoToPage(1),
                  child: const Text('Continuar'),
                )
              else if (!last) ...[
                FilledButton(
                  onPressed: () => onGoToPage(page + 1),
                  child: const Text('Continuar'),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  onPressed: () => onGoToPage(page - 1),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: const Text('Voltar'),
                ),
              ] else ...[
                FilledButton(
                  onPressed: () => onFinish(login: false),
                  child: const Text('Começar a explorar'),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  onPressed: () => onFinish(login: true),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: const Text('Entrar na minha conta'),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  onPressed: () => onGoToPage(page - 1),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: const Text('Voltar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({
    required this.index,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Ir para a etapa ${index + 1} de $count',
    child: SizedBox(
      width: 48,
      height: 48,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Center(
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            width: selected ? 24 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: selected
                  ? EmeraldColors.primary
                  : Theme.of(context).colorScheme.outline,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
          ),
        ),
      ),
    ),
  );
}

class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({required this.data});

  final OnboardingSlide data;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 900) {
        return _wideLayout(context, constraints);
      }
      return _narrowLayout(context);
    },
  );

  Widget _wideLayout(BuildContext context, BoxConstraints constraints) {
    final minHeight = (constraints.maxHeight - AppSpacing.xl).clamp(
      0.0,
      double.infinity,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 5,
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: _illustration(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xl),
          Expanded(
            flex: 4,
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_copy(context)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _narrowLayout(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.sm,
      AppSpacing.md,
      AppSpacing.md,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _illustration(),
            const SizedBox(height: AppSpacing.lg),
            _copy(context),
          ],
        ),
      ),
    ),
  );

  Widget _illustration() {
    final illustration = OnboardingIllustration(visual: data.visual);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 120),
      child: illustration,
    );
  }

  Widget _copy(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(data.title, style: theme.textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.sm),
        Text(
          data.body,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: EmeraldColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          data.chips.join(' · '),
          style: theme.textTheme.labelSmall?.copyWith(
            color: EmeraldColors.textMuted,
            letterSpacing: .2,
          ),
        ),
      ],
    );
  }
}
