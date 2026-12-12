import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/cubits/settings_cubit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';

class AuthHeaderWidget extends StatelessWidget {
  const AuthHeaderWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final settingsCubit = context.read<SettingsCubit>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Flexible: en pantallas angostas el nombre se recorta en vez de desbordar.
        Flexible(
          child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space6),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: AppDimensions.borderRadiusMd,
              ),
              child: Icon(
                Icons.monitor_heart,
                color: colors.primary,
                size: AppDimensions.iconMd,
              ),
            ),
            AppDimensions.hGap8,
            Flexible(
              child: Text(
                l10n.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.heading3(context).copyWith(
                  color: colors.primary,
                ),
              ),
            ),
          ],
        ),
        ),

        // ── Actions ──
        Row(
          children: [
            IconButton(
              icon: Icon(
                isDark ? LucideIcons.sun : LucideIcons.moon,
                size: AppDimensions.iconMd,
                color: colors.textMuted,
              ),
              onPressed: settingsCubit.toggleTheme,
              tooltip: 'Alternar tema',
            ),
            TextButton(
              onPressed: settingsCubit.toggleLocale,
              child: Text(
                Localizations.localeOf(context).languageCode.toUpperCase(),
                style: AppTypography.labelLarge(context).copyWith(
                  color: colors.textBody,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}