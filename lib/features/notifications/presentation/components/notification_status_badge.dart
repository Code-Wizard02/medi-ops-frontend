import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../domain/notifications_models.dart';

class NotificationStatusBadge extends StatelessWidget {
  const NotificationStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) = notificationStatusInfo(status);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

class NotificationChannelChip extends StatelessWidget {
  const NotificationChannelChip(this.channel, {super.key});

  final String channel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isWhatsapp = channel == 'WHATSAPP';
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space8,
        vertical: AppDimensions.space4,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isWhatsapp ? LucideIcons.messageCircle : LucideIcons.mail,
            size: 12,
            color: isWhatsapp ? colors.success : colors.primary,
          ),
          AppDimensions.hGap4,
          Text(
            notificationChannelLabel(channel),
            style: AppTypography.caption(context).copyWith(
              color: colors.textBody,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
