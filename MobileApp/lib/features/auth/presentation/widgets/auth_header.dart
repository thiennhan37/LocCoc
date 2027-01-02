import 'package:flutter/material.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/lc_tokens.dart';

/// App mark (76px tile) used on the auth and onboarding screens.
class LocCocLogo extends StatelessWidget {
  const LocCocLogo({super.key, this.size = 76});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: AppStrings.appName,
    image: true,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * 24 / 76),
      child: Image.asset(
        'assets/images/loccoc_logo.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, _, _) => ColoredBox(
          color: const Color(0xFFC23E2C),
          child: SizedBox.square(dimension: size),
        ),
      ),
    ),
  );
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Column(
      children: [
        const LocCocLogo(),
        const SizedBox(height: 8),
        Text(
          AppStrings.appName,
          style: TextStyle(
            fontSize: 30,
            height: 1.3,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            color: t.text,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          AppStrings.appTagline,
          textAlign: TextAlign.center,
          style: LcType.body.copyWith(color: t.text2, height: 1.45),
        ),
      ],
    );
  }
}
