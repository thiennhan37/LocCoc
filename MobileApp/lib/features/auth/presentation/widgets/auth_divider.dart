import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_strings.dart';

class AuthDivider extends StatelessWidget {
  final String text;

  const AuthDivider({super.key, this.text = AppStrings.orDivider});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Divider(color: context.lc.line, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
              color: context.lc.text3,
            ),
          ),
        ),
        Expanded(child: Divider(color: context.lc.line, thickness: 1)),
      ],
    );
  }
}
