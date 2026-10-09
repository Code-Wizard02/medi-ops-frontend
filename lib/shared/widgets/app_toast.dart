import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Thin facade over [ShadToaster] so presentation code expresses intent
/// (`showSuccessToast`) instead of rebuilding toast widgets inline.
extension AppToastX on BuildContext {
  void showSuccessToast({required String title, required String message}) {
    ShadToaster.of(this).show(
      ShadToast(title: Text(title), description: Text(message)),
    );
  }

  void showErrorToast({required String title, required String message}) {
    ShadToaster.of(this).show(
      ShadToast.destructive(title: Text(title), description: Text(message)),
    );
  }
}