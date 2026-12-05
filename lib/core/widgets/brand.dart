import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_theme.dart';

class BrandIcon extends StatelessWidget {
  const BrandIcon({this.size = 24, super.key});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Prova Social',
    image: true,
    child: SvgPicture.asset(
      'assets/branding/app_icon.svg',
      width: size,
      height: size,
    ),
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({this.size = 48, super.key});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Prova Social',
    image: true,
    child: Image.asset(
      'assets/branding/app_icon.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    ),
  );
}

class BrandLockup extends StatelessWidget {
  const BrandLockup({this.compact = false, super.key});
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BrandMark(size: compact ? 42 : 50),
      const SizedBox(width: 10),
      if (!compact)
        Text.rich(
          TextSpan(
            style: const TextStyle(
              fontSize: AppTypography.wordmark,
              fontWeight: FontWeight.w800,
              letterSpacing: -.7,
            ),
            children: [
              const TextSpan(
                text: 'Prova ',
                style: TextStyle(color: EmeraldColors.textPrimary),
              ),
              TextSpan(
                text: 'Social',
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ],
          ),
        ),
    ],
  );
}
