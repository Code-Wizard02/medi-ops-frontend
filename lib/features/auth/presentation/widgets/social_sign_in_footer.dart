import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import 'google_sign_in_button.dart';

class SocialSignInFooter extends StatelessWidget {
  const SocialSignInFooter({super.key, required this.onGooglePressed});

  final VoidCallback onGooglePressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppDimensions.gap32,
        _LabeledDivider(label: AppLocalizations.of(context)!.orContinueWith),
        AppDimensions.gap32,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [GoogleSignInButton(onPressed: onGooglePressed)],
        ),
      ],
    );
  }
}

class _LabeledDivider extends StatelessWidget {
  const _LabeledDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final divider = Expanded(
      child: Divider(color: AppColors.of(context).border),
    );

    return Row(
      children: [
        divider,
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: AppDimensions.space16),
          child: Text(label, style: AppTypography.caption(context)),
        ),
        divider,
      ],
    );
  }
}