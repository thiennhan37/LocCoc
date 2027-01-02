import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/lc_tokens.dart';
import '../theme/phosphor_icons.dart';

/// "Ô nhập" from the design: label above, 54px box, hint or error below.
class CustomTextField extends StatefulWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final bool isPassword;
  final IconData? prefixIcon;
  final String? Function(String?)? validator;
  final FocusNode? focusNode;
  final FocusNode? nextFocusNode;
  final TextInputAction textInputAction;
  final Function(String)? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? helper;
  final bool enabled;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;

  const CustomTextField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboardType = TextInputType.text,
    this.isPassword = false,
    this.prefixIcon,
    this.validator,
    this.focusNode,
    this.nextFocusNode,
    this.textInputAction = TextInputAction.next,
    this.onChanged,
    this.onSubmitted,
    this.helper,
    this.enabled = true,
    this.autofillHints,
    this.inputFormatters,
  });

  @override
  State<CustomTextField> createState() => _CustomTextFieldState();
}

class _CustomTextFieldState extends State<CustomTextField> {
  bool _obscureText = true;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: LcType.label.copyWith(color: t.text)),
        const SizedBox(height: 8),
        TextFormField(
          controller: widget.controller,
          keyboardType: widget.keyboardType,
          obscureText: widget.isPassword ? _obscureText : false,
          focusNode: widget.focusNode,
          enabled: widget.enabled,
          autofillHints: widget.autofillHints,
          inputFormatters: widget.inputFormatters,
          textInputAction: widget.textInputAction,
          onChanged: widget.onChanged,
          onFieldSubmitted: (value) {
            if (widget.nextFocusNode != null) {
              FocusScope.of(context).requestFocus(widget.nextFocusNode);
            }
            widget.onSubmitted?.call(value);
          },
          validator: widget.validator,
          errorBuilder: (context, error) => LcFieldMessage(error, error: true),
          style: LcType.body.copyWith(color: t.text),
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: widget.prefixIcon != null
                ? Icon(widget.prefixIcon, color: t.text2, size: 20)
                : null,
            suffixIcon: widget.isPassword
                ? IconButton(
                    tooltip: _obscureText ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    icon: Icon(
                      _obscureText
                          ? PhosphorIconsRegular.eye
                          : PhosphorIconsRegular.eyeSlash,
                      color: t.text2,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _obscureText = !_obscureText),
                  )
                : null,
          ),
        ),
        if (widget.helper != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LcFieldMessage(widget.helper!),
          ),
      ],
    );
  }
}

/// Hint or error line under a field: small icon + caption.
class LcFieldMessage extends StatelessWidget {
  const LcFieldMessage(this.text, {super.key, this.error = false});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final color = error ? t.danger : t.text2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            error ? PhosphorIconsFill.warningCircle : PhosphorIconsRegular.info,
            size: 15,
            color: color,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: LcType.caption.copyWith(color: color)),
        ),
      ],
    );
  }
}
