import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../domain/panic_models.dart';

class PanicDeliveryBadge extends StatelessWidget {
  const PanicDeliveryBadge(this.delivery, {super.key});

  final String delivery;

  @override
  Widget build(BuildContext context) => StatusBadge(
    label: panicDeliveryStatusLabels[delivery] ?? delivery,
    type: switch (delivery) {
      'DELIVERED' || 'READ' => StatusType.success,
      'SENT' || 'SENDING' => StatusType.info,
      'FAILED' => StatusType.error,
      'PENDING' => StatusType.warning,
      _ => StatusType.neutral,
    },
    showDot: false,
  );
}

class PanicStatusBadge extends StatelessWidget {
  const PanicStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) => StatusBadge(
    label: panicStatusLabels[status] ?? status,
    type: switch (status) {
      'OPEN' => StatusType.error,
      'ACKNOWLEDGED' => StatusType.warning,
      _ => StatusType.neutral,
    },
    showDot: status != 'CLOSED',
  );
}

/// Una alerta en la vista del paciente o del tutor: estado y resultado, sin notas internas.
class SubjectAlertTile extends StatelessWidget {
  const SubjectAlertTile({super.key, required this.alert});

  final PanicAlert alert;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final org = alert.organizationName.isEmpty ? 'Organización' : alert.organizationName;
    final detail = switch (alert.status) {
      'OPEN' => 'En la bandeja del personal; aún nadie la reconoce.',
      'ACKNOWLEDGED' =>
        'Reconocida el ${formatPanicTime(alert.acknowledgedAt)}'
            '${alert.acknowledgedByName != null ? ' por ${alert.acknowledgedByName}' : ''}.',
      _ =>
        'Cerrada el ${formatPanicTime(alert.closedAt)}'
            '${alert.outcome != null ? ': ${panicOutcomeLabels[alert.outcome] ?? alert.outcome}' : ''}.',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${formatPanicTime(alert.createdAt)} · $org',
                  style: AppTypography.labelMedium(context),
                ),
              ),
              PanicStatusBadge(alert.status),
            ],
          ),
          AppDimensions.gap4,
          Text(detail, style: muted),
          if (alert.retries > 0) Text('Intentos repetidos: ${alert.retries}', style: muted),
        ],
      ),
    );
  }
}

/// Una alerta en la bandeja del personal (HU-042): todo lo que guarda la alerta.
class StaffAlertCard extends StatelessWidget {
  const StaffAlertCard({super.key, required this.alert, this.actions = const []});

  final PanicAlert alert;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: colors.textMuted),
          AppDimensions.hGap8,
          Expanded(child: Text(text, style: AppTypography.bodySmall(context))),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space12),
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: alert.isOpen ? colors.errorContainer.withValues(alpha: 0.3) : colors.surface,
        border: Border.all(color: alert.isOpen ? colors.error : colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.siren, size: 18, color: colors.error),
              AppDimensions.hGap8,
              Expanded(
                child: Text(
                  alert.patientName.isEmpty ? alert.patientId : alert.patientName,
                  style: AppTypography.labelLarge(context),
                ),
              ),
              PanicStatusBadge(alert.status),
            ],
          ),
          AppDimensions.gap8,
          line(
            LucideIcons.clock,
            '${formatPanicTime(alert.createdAt)}'
            '${alert.byGuardian ? ' · la activó ${alert.requestedByName ?? 'un tutor'} (tutor)' : ' · la activó el paciente'}'
            '${alert.retries > 0 ? ' · ${alert.retries} intento(s) más' : ''}',
          ),
          if (alert.message != null) line(LucideIcons.messageSquare, '«${alert.message}»'),
          if (alert.contactPhone != null)
            line(LucideIcons.phone, 'Teléfono en la ficha: ${alert.contactPhone}'),
          if (alert.acknowledgedAt != null)
            line(
              LucideIcons.eye,
              'Reconocida el ${formatPanicTime(alert.acknowledgedAt)}'
              '${alert.acknowledgedByName != null ? ' por ${alert.acknowledgedByName}' : ''}'
              '${alert.acknowledgeNote != null ? ': ${alert.acknowledgeNote}' : ''}',
            ),
          if (alert.recipients.isNotEmpty) ...[
            AppDimensions.gap8,
            Text('Avisos a destinatarios', style: AppTypography.labelMedium(context)),
            AppDimensions.gap4,
            for (final r in alert.recipients)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDimensions.space4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.channel != null && r.channel!.isNotEmpty
                            ? '• ${r.label} (${r.channel == 'WHATSAPP' ? 'WhatsApp' : 'Correo'})'
                            : '• ${r.label}',
                        style: muted,
                      ),
                    ),
                    AppDimensions.hGap8,
                    PanicDeliveryBadge(r.delivery),
                  ],
                ),
              ),
          ],
          if (actions.isNotEmpty) ...[
            AppDimensions.gap12,
            Wrap(
              spacing: AppDimensions.space8,
              runSpacing: AppDimensions.space8,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

/// Reconocer: nota opcional (AP-96).
class AcknowledgeAlertDialog extends StatefulWidget {
  const AcknowledgeAlertDialog({super.key, required this.patientName});

  final String patientName;

  static Future<String?> show(BuildContext context, String patientName) => showShadDialog<String>(
    context: context,
    builder: (_) => AcknowledgeAlertDialog(patientName: patientName),
  );

  @override
  State<AcknowledgeAlertDialog> createState() => _AcknowledgeAlertDialogState();
}

class _AcknowledgeAlertDialogState extends State<AcknowledgeAlertDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ShadDialog(
    title: const Text('Reconocer alerta'),
    description: Text('Indica al equipo que estás atendiendo la alerta de ${widget.patientName}.'),
    constraints: const BoxConstraints(maxWidth: 480),
    actions: [
      ShadButton.outline(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      ShadButton(
        onPressed: () => Navigator.of(context).pop(_note.text),
        child: const Text('Reconocer'),
      ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
      child: ShadTextarea(
        controller: _note,
        placeholder: const Text('Nota (opcional), p. ej. «Llamando al paciente»'),
        minHeight: 64,
      ),
    ),
  );
}

/// Cerrar: qué se hizo y una nota obligatoria (AP-96). No se afirma que la ayuda llegó.
class CloseAlertDialog extends StatefulWidget {
  const CloseAlertDialog({super.key, required this.patientName});

  final String patientName;

  static Future<(String, String)?> show(BuildContext context, String patientName) =>
      showShadDialog<(String, String)>(
        context: context,
        builder: (_) => CloseAlertDialog(patientName: patientName),
      );

  @override
  State<CloseAlertDialog> createState() => _CloseAlertDialogState();
}

class _CloseAlertDialogState extends State<CloseAlertDialog> {
  String _outcome = 'CONTACTED';
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _valid => _note.text.trim().length >= 5;

  @override
  Widget build(BuildContext context) {
    final muted = AppTypography.bodySmall(context).copyWith(color: AppColors.of(context).textMuted);
    return ShadDialog(
      title: const Text('Cerrar alerta'),
      description: Text(
        'Registra qué se hizo con la alerta de ${widget.patientName}. Cerrar no confirma que '
        'la ayuda llegó; sólo deja constancia de tu acción.',
      ),
      constraints: const BoxConstraints(maxWidth: 520),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _valid ? () => Navigator.of(context).pop((_outcome, _note.text)) : null,
          child: const Text('Cerrar alerta'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Acción realizada'),
            AppDimensions.gap8,
            ShadSelect<String>(
              initialValue: _outcome,
              minWidth: 300,
              options: [
                for (final e in panicOutcomeLabels.entries)
                  ShadOption(value: e.key, child: Text(e.value)),
              ],
              selectedOptionBuilder: (context, v) => Text(panicOutcomeLabels[v] ?? v),
              onChanged: (v) => setState(() => _outcome = v ?? _outcome),
            ),
            AppDimensions.gap12,
            ShadTextarea(
              controller: _note,
              placeholder: const Text('Qué se hizo *'),
              minHeight: 72,
              onChanged: (_) => setState(() {}),
            ),
            AppDimensions.gap8,
            Text('* La nota es obligatoria (5 caracteres o más).', style: muted),
          ],
        ),
      ),
    );
  }
}
