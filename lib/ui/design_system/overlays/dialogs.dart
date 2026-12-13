import 'package:flutter/material.dart';

import '../tokens/ui_text_scale.dart';
import '../tokens/ui_theme.dart';
import '../tokens/ui_tone.dart';
import '../widgets/buttons.dart';
import '../widgets/status.dart';
import 'glass_routes.dart';

/// Themed [AlertDialog] with the package's rounded, roomy layout. Use it inside
/// [showUiDialog]; [showUiConfirm] already does.
AlertDialog uiAlertDialog(
  BuildContext context, {
  required Widget title,
  required Widget content,
  required List<Widget> actions,
}) {
  final ui = context.ui;
  return AlertDialog(
    backgroundColor: ui.colors.surface,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
    titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 10),
    contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
    actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    shape: RoundedRectangleBorder(borderRadius: ui.shape.dialogRadius),
    title: title,
    content: content,
    actions: actions,
  );
}

/// Pill-shaped text action for [uiAlertDialog].
Widget uiDialogAction(
  BuildContext context,
  String label,
  VoidCallback onPressed, {
  Color? color,
  bool strong = true,
}) {
  final ui = context.ui;
  return TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: ui.shape.pillRadius),
    ),
    child: Text(
      label,
      style: ui.typography.strong(
        14,
        weight: strong ? FontWeight.w700 : FontWeight.w600,
        color: color ?? (strong ? ui.colors.accent : ui.colors.textSecondary),
      ),
    ),
  );
}

/// Body of a decision dialog: optional icon box, title, text and two stacked
/// full-width buttons, the confirming one first.
///
/// The buttons say the whole verb ("Keep prescription" / "Cancel prescription"):
/// never two "Cancel" with opposite meanings. Max 440 wide, 26 radius.
class UiConfirmDialog extends StatelessWidget {
  const UiConfirmDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.keepLabel,
    required this.onConfirm,
    required this.onKeep,
    this.body,
    this.content,
    this.icon,
    this.danger = false,
  });

  final String title;
  final String? body;

  /// Something to fill in before confirming (a reason field), under [body].
  final Widget? content;
  final String confirmLabel;
  final String keepLabel;

  /// Null disables the confirm button (e.g. until [content] is filled in).
  final VoidCallback? onConfirm;
  final VoidCallback onKeep;
  final IconData? icon;

  /// Red confirm button and error-tinted icon box.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Material(
            color: ui.colors.surface,
            shape: RoundedRectangleBorder(borderRadius: ui.shape.dialogRadius),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (icon != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: UiIconBox(
                            icon: icon!,
                            tone: danger ? UiTone.error : UiTone.brand,
                            size: 44,
                          ),
                        ),
                      ),
                    Text(title, style: ui.text.section.copyWith(fontSize: 19)),
                    if (body != null) ...[
                      const SizedBox(height: 8),
                      Text(body!, style: ui.text.body),
                    ],
                    if (content != null) ...[const SizedBox(height: 16), content!],
                    const SizedBox(height: 20),
                    UiButton(
                      label: confirmLabel,
                      onPressed: onConfirm,
                      variant: danger ? UiButtonVariant.danger : UiButtonVariant.primary,
                      expand: true,
                    ),
                    const SizedBox(height: 8),
                    UiButton(
                      label: keepLabel,
                      onPressed: onKeep,
                      variant: UiButtonVariant.secondary,
                      expand: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two-button confirmation. Resolves to `true` only if the user confirmed;
/// dismissing the dialog counts as `false`. [danger] colors the confirm action
/// red (for deletions). [cancelLabel] should name what is kept ("Keep prescription").
Future<bool> showUiConfirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String? cancelLabel,
  bool danger = false,
  IconData? icon,
}) async {
  final ok = await showUiDialog<bool>(
    context: context,
    builder: (dctx) => UiConfirmDialog(
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      keepLabel: cancelLabel ?? MaterialLocalizations.of(dctx).cancelButtonLabel,
      icon: icon,
      danger: danger,
      onConfirm: () => Navigator.of(dctx).pop(true),
      onKeep: () => Navigator.of(dctx).pop(false),
    ),
  );
  return ok ?? false;
}
