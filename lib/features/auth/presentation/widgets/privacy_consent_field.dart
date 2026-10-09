import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import 'privacy_notice_dialog.dart';

class PrivacyConsentField extends StatelessWidget {
  const PrivacyConsentField({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return FormField<bool>(
      initialValue: false,
      validator: (accepted) =>
          accepted == true ? null : l10n.privacyNoticeRequired,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ShadCheckbox(
                value: field.value ?? false,
                onChanged: field.didChange,
              ),
              Flexible(
                child: GestureDetector(
                  onTap: () => PrivacyNoticeDialog.show(context),
                  child: const _ConsentLabel(),
                ),
              ),
            ],
          ),
          if (field.errorText case final errorText?) _FieldErrorText(errorText),
        ],
      ),
    );
  }
}

class _ConsentLabel extends StatelessWidget {
  const _ConsentLabel();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final baseStyle = AppTypography.bodyMedium(context);

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${l10n.privacyNoticeCheckbox} ',
            style: baseStyle.copyWith(color: colors.textMuted),
          ),
          TextSpan(
            text: l10n.privacyNoticeLink,
            style: baseStyle.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldErrorText extends StatelessWidget {
  const _FieldErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppDimensions.space12,
        top: AppDimensions.space4,
      ),
      child: Text(
        message,
        style: AppTypography.caption(context).copyWith(
          color: AppColors.of(context).error,
        ),
      ),
    );
  }
}