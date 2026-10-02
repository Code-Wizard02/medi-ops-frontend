import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';

/// Reusable text field for authentication forms.
///
/// Uses [ShadInputFormField] with consistent styling from the design system.
class AuthTextField extends StatefulWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hintText,
    required this.prefixIcon,
    this.isPassword = false,
    this.validator,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final String hintText;
  final IconData prefixIcon;
  final bool isPassword;
  final String? Function(String)? validator;
  final TextInputType? keyboardType;

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  late bool _obscureText;

  @override
  void initState() {
    super.initState();
    _obscureText = widget.isPassword;
  }

  void _toggleObscureText() {
    setState(() {
      _obscureText = !_obscureText;
    });
  }

  @override
  void didUpdateWidget(covariant AuthTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPassword != widget.isPassword) {
      _obscureText = widget.isPassword;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label.toUpperCase(),
          style: AppTypography.overline(context),
        ),
        AppDimensions.gap8,
        ShadInputFormField(
          controller: widget.controller,
          obscureText: _obscureText,
          validator: widget.validator,
          keyboardType: widget.keyboardType,
          placeholder: Text(widget.hintText),
          leading: Padding(
            padding: const EdgeInsets.only(right: AppDimensions.space8),
            child: Icon(
              widget.prefixIcon,
              color: colors.textMuted,
              size: AppDimensions.iconMd,
            ),
          ),
          trailing: widget.isPassword
              ? GestureDetector(
                  onTap: _toggleObscureText,
                  child: Icon(
                    _obscureText ? LucideIcons.eyeOff : LucideIcons.eye,
                    color: colors.textMuted,
                    size: AppDimensions.iconMd,
                  ),
                )
              : null,
        ),
      ],
    );
  }
}