import 'package:flutter/material.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/lc_tokens.dart';

class AuthDivider extends StatelessWidget {
  final String text;

  const AuthDivider({super.key, this.text = AppStrings.orDivider});

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Row(
      children: [
        Expanded(child: Divider(color: t.line, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(text, style: LcType.caption.copyWith(color: t.text3)),
        ),
        Expanded(child: Divider(color: t.line, thickness: 1)),
      ],
    );
  }
}
