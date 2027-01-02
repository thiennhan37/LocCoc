import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/app_strings.dart';

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // LocCoc Logo Badge
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: context.lc.accentSoft,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: context.lc.accent.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: context.lc.accent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.photo_camera_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // App Title
        Text(
          AppStrings.appName,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
            color: context.lc.text,
          ),
        ),
        const SizedBox(height: 6),

        // App Tagline
        Text(
          AppStrings.appTagline,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: context.lc.text2,
          ),
        ),
      ],
    );
  }
}
