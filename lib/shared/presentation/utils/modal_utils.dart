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
    required Widget child,
  }) {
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
        builder: (context) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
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
                              style: AppTypography.heading3(context)),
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
                          style: AppTypography.bodySmall(context)),
                    ),
                  ],
                  Divider(height: 1, color: colors.border),
                  Flexible(child: child),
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
      builder: (dialogContext) {
        return ShadDialog(
          title: Text(title),
          description: description != null ? Text(description) : null,
          child: child,
        );
      },
    );
  }
}