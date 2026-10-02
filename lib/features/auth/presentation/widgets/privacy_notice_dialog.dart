import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';

/// Informational dialog displaying the privacy notice template.
class PrivacyNoticeDialog extends StatelessWidget {
  const PrivacyNoticeDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (context) => const PrivacyNoticeDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadiusXl),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
            maxWidth: AppDimensions.maxWidthMedium, maxHeight: 800),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ──
            Container(
              width: double.infinity,
              padding: AppDimensions.paddingCard,
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(
                  bottom: BorderSide(color: colors.border),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.privacyNoticeTitle,
                      style: AppTypography.heading2(context),
                    ),
                  ),
                  IconButton(
                    icon: Icon(LucideIcons.x,
                        color: colors.textMuted,
                        size: AppDimensions.iconMd),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // ── Body ──
            Flexible(
              child: SingleChildScrollView(
                padding: AppDimensions.paddingCard,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Warning banner
                    Container(
                      padding: AppDimensions.paddingCardCompact,
                      decoration: BoxDecoration(
                        color: colors.warningContainer,
                        borderRadius: AppDimensions.borderRadiusMd,
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.alertTriangle,
                              color: colors.onWarning,
                              size: AppDimensions.iconMd),
                          AppDimensions.hGap12,
                          Expanded(
                            child: Text(
                              'ESTO ES UN TEMPLATE DE PRUEBA',
                              style:
                                  AppTypography.labelLarge(context).copyWith(
                                color: colors.onWarning,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppDimensions.gap24,
                    Text(
                      l10n.privacyNoticeTitle,
                      style: AppTypography.heading2(context),
                    ),
                    AppDimensions.gap16,
                    Text(
                      'Este documento es un marcador de posición (placeholder) para el futuro Aviso de Privacidad de MediOps. '
                      'El contenido legal y las normativas aplicables se insertarán aquí antes del lanzamiento a producción.',
                      style: AppTypography.bodyLarge(context),
                    ),
                    AppDimensions.gap16,
                    Text(
                      'En este espacio se detallarán aspectos como:',
                      style: AppTypography.bodyLarge(context)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    AppDimensions.gap8,
                    ...[
                      'Identidad y domicilio del responsable.',
                      'Datos personales que serán sometidos a tratamiento.',
                      'Finalidades del tratamiento de datos.',
                      'Opciones y medios para limitar el uso o divulgación de los datos.',
                      'Medios para ejercer los derechos ARCO (Acceso, Rectificación, Cancelación y Oposición).',
                      'Transferencias de datos.',
                      'Cambios al Aviso de Privacidad.',
                    ].map((text) => _BulletPoint(text)),
                  ],
                ),
              ),
            ),

            // ── Footer ──
            Container(
              width: double.infinity,
              padding: AppDimensions.paddingCard,
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.border)),
              ),
              child: ShadButton(
                onPressed: () => Navigator.of(context).pop(),
                width: double.infinity,
                child: const Text('Cerrar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BulletPoint extends StatelessWidget {
  const _BulletPoint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.space4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 7, right: AppDimensions.space8),
            decoration: BoxDecoration(
              color: colors.textMuted,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(text, style: AppTypography.bodyLarge(context)),
          ),
        ],
      ),
    );
  }
}
