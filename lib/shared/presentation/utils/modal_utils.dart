import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimensions.dart';
import '../../theme/app_typography.dart';

abstract class AppModalUtils {
  /// Shows a responsive modal:
  /// - On mobile: A styled `showModalBottomSheet`
  /// - On desktop: A `ShadDialog`
  static Future<T?> showResponsiveModal<T>({
    required BuildContext context,
    required String title,
    String? description,
    IconData? icon,
    Widget? child,
    Widget Function(BuildContext modalContext)? builder,
  }) {
    assert(
      child != null || builder != null,
      'Either child or builder must be provided to showResponsiveModal',
    );
    final isMobile = MediaQuery.of(context).size.width < 768;
    final colors = AppColors.of(context);

    if (isMobile) {
      return showModalBottomSheet<T>(
        context: context,
        useRootNavigator: true,
        backgroundColor: colors.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (modalContext) {
          final content = builder != null ? builder(modalContext) : child!;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(modalContext).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppDimensions.space16),
                    child: Row(
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: colors.primary),
                          AppDimensions.hGap12,
                        ],
                        Expanded(
                          child: Text(title,
                              style: AppTypography.heading3(modalContext)),
                        ),
                      ],
                    ),
                  ),
                  if (description != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        left: AppDimensions.space16,
                        right: AppDimensions.space16,
                        bottom: AppDimensions.space16,
                      ),
                      child: Text(description,
                          style: AppTypography.bodySmall(modalContext)),
                    ),
                  ],
                  Divider(height: 1, color: colors.border),
                  Flexible(child: content),
                ],
              ),
            ),
          );
        },
      );
    }

    // Desktop
    return showDialog<T>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) {
        final content = builder != null ? builder(dialogContext) : child!;
        return ShadDialog(
          title: Text(title),
          description: description != null ? Text(description) : null,
          child: content,
        );
      },
    );
  }
}
