import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'app_loading.dart';

/// Full-width primary action that swaps itself for a spinner while busy.
///
/// Centralizes the `isLoading ? AppLoading() : ShadButton(...)` pattern
/// repeated across every form submission in the app.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
  });

  final String label;

  /// Passing `null` renders the button in its disabled state.
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const AppLoading();

    return ShadButton(
      onPressed: onPressed,
      width: double.infinity,
      child: Text(label),
    );
  }
}