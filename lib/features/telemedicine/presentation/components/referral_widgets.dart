import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart'
    show RadioCard, accessScopeOptions, dayMonth, whenInSentence;
import '../../../patients/presentation/components/patient_dialogs.dart' show askReason, toast;
import '../../../scheduling/domain/scheduling_models.dart' show Doctor;
import '../../domain/telemedicine_models.dart';
import '../../infrastructure/telemedicine_repository.dart';

class ReferralStatusBadge extends StatelessWidget {
  const ReferralStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) = referralStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

/// Una interconsulta: quién la pide, a quién, motivo, alcance, vigencia y desenlace.
class ReferralTile extends StatelessWidget {
  const ReferralTile({
    super.key,
    required this.referral,
    this.showPatient = false,
    this.actions = const [],
  });

  final Referral referral;
  final bool showPatient;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final r = referral;
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  showPatient
                      ? (r.patientName.isNotEmpty ? r.patientName : r.patientId)
                      : '${r.requesterLabel} → ${r.receiverLabel}',
                  style: AppTypography.labelMedium(context),
                ),
              ),
              ReferralStatusBadge(r.status),
            ],
          ),
          if (showPatient) Text('Pedida por ${r.requesterLabel}', style: muted),
          AppDimensions.gap4,
          Text(r.reason),
          AppDimensions.gap4,
          Text(
            '${referralScopeLabels[r.scope] ?? r.scope} · solicitada el '
            '${formatMoment(r.createdAt)} · vence el ${formatMoment(r.expiresAt)}',
            style: muted,
          ),
          if ((r.conclusion ?? '').isNotEmpty) ...[
            AppDimensions.gap8,
            Text('Conclusión', style: AppTypography.labelMedium(context)),
            Text(r.conclusion!),
            Text('${r.receiverLabel} · ${formatMoment(r.resolvedAt)}', style: muted),
          ],
          if ((r.responseReason ?? '').isNotEmpty) ...[
            AppDimensions.gap4,
            Text('Motivo del rechazo: ${r.responseReason}', style: muted),
          ],
          if (r.whatsappRoutingUri != null) ...[
            AppDimensions.gap8,
            Wrap(
              spacing: AppDimensions.space8,
              runSpacing: AppDimensions.space4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  leading: const Icon(LucideIcons.messageCircle, size: 14),
                  onPressed: () async {
                    final ok = await launchUrl(
                      r.whatsappRoutingUri!,
                      mode: LaunchMode.externalApplication,
                      webOnlyWindowName: '_blank',
                    );
                    if (!ok && context.mounted) {
                      toast(context, 'No se pudo abrir WhatsApp.', error: true);
                    }
                  },
                  child: const Text('Abrir en WhatsApp'),
                ),
                Text(
                  'Canal externo informativo: evita compartir datos clínicos sensibles fuera de '
                  'MEDI OPS.',
                  style: muted,
                ),
              ],
            ),
          ],
          if (actions.isNotEmpty) ...[
            AppDimensions.gap8,
            Wrap(alignment: WrapAlignment.end, spacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}

/// Las acciones del receptor sobre una interconsulta (HU-037). Devuelve true si cambió.
List<Widget> receiverActions(
  BuildContext context, {
  required String organizationId,
  required Referral referral,
  required String userId,
  required VoidCallback onChanged,
}) {
  if (referral.receiverUserId != userId) return const [];
  final repo = serviceLocator<TelemedicineRepository>();
  final r = referral;

  Future<void> run(Future<AppResult<Referral>> request, String ok) async {
    final result = await request;
    if (!context.mounted) return;
    switch (result) {
      case Success():
        toast(context, ok);
        onChanged();
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  if (r.isPending) {
    return [
      UiButton(
        label: 'Rechazar',
        variant: UiButtonVariant.secondary,
        size: UiButtonSize.sm,
        onPressed: () async {
          final reason = await askReason(
            context,
            title: '¿Rechazar la interconsulta?',
            body: 'El médico que la pidió verá el motivo.',
            icon: Icons.close_rounded,
            confirm: 'Rechazar interconsulta',
            keep: 'Volver',
            danger: true,
          );
          if (reason == null || !context.mounted) return;
          await run(
            repo.reject(organizationId, r.patientId, r.referralId, reason),
            'Interconsulta rechazada.',
          );
        },
      ),
      UiButton(
        label: 'Aceptar',
        size: UiButtonSize.sm,
        onPressed: () => run(
          repo.accept(organizationId, r.patientId, r.referralId),
          'Interconsulta aceptada: puedes consultar el expediente hasta el '
          '${formatMoment(r.expiresAt)}.',
        ),
      ),
    ];
  }
  if (r.isAccepted) {
    return [
      UiButton(
        label: 'Cerrar con conclusión',
        size: UiButtonSize.sm,
        onPressed: () async {
          final conclusion = await CloseReferralDialog.show(context, r);
          if (conclusion == null || !context.mounted) return;
          await run(
            repo.close(organizationId, r.patientId, r.referralId, conclusion),
            'Interconsulta cerrada. La conclusión quedó en el expediente.',
          );
        },
      ),
    ];
  }
  return const [];
}

/// Lo que define quien pide la interconsulta (HU-036).
class ReferralInput {
  const ReferralInput(this.receiverUserId, this.reason, this.scope, this.days);

  final String receiverUserId;
  final String reason;
  final String scope;
  final int days;
}

/// Pedir una segunda opinión a otro médico de la organización (HU-036), en una hoja con
/// los mismos controles que «Solicitar acceso».
Future<ReferralInput?> showRequestReferralSheet(
  BuildContext context, {
  required String patientName,
  required List<Doctor> doctors,
}) => showUiSheet<ReferralInput>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => RequestReferralSheet(patientName: patientName, doctors: doctors),
);

const _referralDays = [3, 7, 14, 30];

class RequestReferralSheet extends StatefulWidget {
  const RequestReferralSheet({super.key, required this.patientName, required this.doctors});

  final String patientName;
  final List<Doctor> doctors;

  @override
  State<RequestReferralSheet> createState() => _RequestReferralSheetState();
}

class _RequestReferralSheetState extends State<RequestReferralSheet> {
  final _reason = TextEditingController();
  late String? _receiver = widget.doctors.length == 1 ? widget.doctors.first.userId : null;
  String _scope = 'NOTAS';
  int _days = 7;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String? get _missing {
    if (_receiver == null) return 'Elige a quién se la pides';
    if (_reason.text.trim().length < 10) return 'Escribe el motivo (10 caracteres o más)';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final missing = _missing;
    final label = ui.text.support.copyWith(color: ui.colors.text, fontWeight: FontWeight.w700);
    final receiver = widget.doctors.where((d) => d.userId == _receiver).firstOrNull;
    return UiSheet(
      title: 'Solicitar interconsulta',
      subtitle: widget.patientName,
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Enviar solicitud',
          icon: Icons.send_outlined,
          expand: !wide,
          reason: missing,
          onPressed: missing == null
              ? () => Navigator.of(
                  context,
                ).pop(ReferralInput(_receiver!, _reason.text.trim(), _scope, _days))
              : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('A quién', style: label),
          const SizedBox(height: 8),
          if (widget.doctors.isEmpty)
            const UiNotice(
              tone: UiTone.warning,
              icon: Icons.person_off_outlined,
              body: 'No hay otros médicos activos en la organización.',
            )
          else
            for (final (i, d) in widget.doctors.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              RadioCard(
                title: d.label,
                leading: UiAvatar(name: d.label, size: 32),
                selected: _receiver == d.userId,
                onTap: () => setState(() => _receiver = d.userId),
              ),
            ],
          const SizedBox(height: 20),
          UiField(
            label: 'Motivo',
            required: true,
            controller: _reason,
            lines: 2,
            hint: 'Por ejemplo, segunda opinión sobre el control de presión',
            help:
                'Lo lee ${receiver?.label ?? 'el médico'} para decidir si la acepta. '
                'Al menos 10 caracteres.',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          Text('Qué podrá consultar', style: label),
          const SizedBox(height: 8),
          for (final (i, (value, title, detail)) in accessScopeOptions.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            RadioCard(
              title: title,
              detail: detail,
              selected: _scope == value,
              onTap: () => setState(() => _scope = value),
            ),
          ],
          const SizedBox(height: 6),
          Text('Nunca más de lo que tu acceso te deja ver.', style: ui.text.meta),
          const SizedBox(height: 20),
          Text('Por cuánto tiempo', style: label),
          const SizedBox(height: 8),
          UiSegmentedToggle<int>.raised(
            segments: [for (final d in _referralDays) UiSegment(value: d, label: '$d días')],
            value: _days,
            onChanged: (d) => setState(() => _days = d),
          ),
          const SizedBox(height: 20),
          const UiNotice(
            tone: UiTone.neutral,
            icon: Icons.chat_bubble_outline_rounded,
            body:
                'Si la acepta, la conversación y los archivos se comparten por WhatsApp, fuera '
                'de MediOps.',
          ),
        ],
      ),
    );
  }
}

const _referralTones = {
  'PENDING': UiTone.warning,
  'ACCEPTED': UiTone.info,
  'CLOSED': UiTone.success,
  'REJECTED': UiTone.error,
  'EXPIRED': UiTone.neutral,
};

/// Una interconsulta en la ficha: motivo, para quién, qué puede ver y hasta cuándo, y su
/// desenlace (rechazo o conclusión). Con WhatsApp cuando ya está aceptada.
class ReferralItem extends StatelessWidget {
  const ReferralItem({
    super.key,
    required this.referral,
    required this.now,
    required this.userId,
    this.actions = const [],
  });

  final Referral referral;
  final DateTime now;

  /// Quién mira: si es el receptor, se dice de quién viene.
  final String userId;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = referral;
    final toMe = r.receiverUserId == userId;
    final status = referralStatusLabels[r.status]?.$1 ?? r.status;
    final open = r.isPending || r.isAccepted;
    final uri = r.whatsappRoutingUri;
    final body = <Widget>[
      if ((r.responseReason ?? '').isNotEmpty)
        Text(
          'Rechazada · «${r.responseReason}»',
          style: ui.text.support.copyWith(color: ui.colors.danger),
        ),
      if ((r.conclusion ?? '').isNotEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: ui.colors.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Conclusión', style: ui.text.meta.copyWith(fontWeight: FontWeight.w700)),
              SelectableText(r.conclusion!, style: ui.text.body),
            ],
          ),
        ),
    ];
    return UiListItem(
      title: r.reason,
      trailing: UiStatusChip(status, tone: _referralTones[r.status] ?? UiTone.neutral),
      detail: [
        toMe ? 'De ${r.requesterLabel}' : 'Para ${r.receiverLabel}',
        referralScopeLabels[r.scope] ?? r.scope,
        if (r.days > 0) '${r.days} días',
      ].join(' · '),
      body: body.isEmpty
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: body),
      meta:
          [
                '${toMe ? 'Pedida' : 'Pedida por ${r.requesterLabel}'} ${whenInSentence(r.createdAt, now)}',
                if (open && r.expiresAt != null) 'vence el ${dayMonth(r.expiresAt!)}',
                if (r.status == 'EXPIRED' && r.expiresAt != null)
                  'venció el ${dayMonth(r.expiresAt!)}',
              ]
              .join(' · ')
              // «4 dic» no se parte al cortar el renglón.
              .replaceAllMapped(
                RegExp(r'(\d) (ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)\b'),
                (m) => '${m[1]}\u00a0${m[2]}',
              ),
      footer: [
        if (uri != null) ...[
          UiButton(
            label: 'Abrir en WhatsApp',
            icon: Icons.chat_bubble_outline_rounded,
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            onPressed: () async {
              final ok = await launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
                webOnlyWindowName: '_blank',
              );
              if (!ok && context.mounted) {
                toast(context, 'No se pudo abrir WhatsApp.', error: true);
              }
            },
          ),
        ],
        ...actions,
        if (uri != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Fuera de MediOps: no compartas datos sensibles.', style: ui.text.meta),
          ),
      ],
    );
  }
}

/// Cerrar la interconsulta con una conclusión, que queda en el expediente (HU-037).
class CloseReferralDialog extends StatefulWidget {
  const CloseReferralDialog({super.key, required this.referral});

  final Referral referral;

  static Future<String?> show(BuildContext context, Referral referral) => showShadDialog<String>(
    context: context,
    builder: (_) => CloseReferralDialog(referral: referral),
  );

  @override
  State<CloseReferralDialog> createState() => _CloseReferralDialogState();
}

class _CloseReferralDialogState extends State<CloseReferralDialog> {
  final _conclusion = TextEditingController();

  @override
  void dispose() {
    _conclusion.dispose();
    super.dispose();
  }

  bool get _ready => _conclusion.text.trim().length >= 10;

  @override
  Widget build(BuildContext context) {
    final r = widget.referral;
    return ShadDialog(
      title: const Text('Cerrar interconsulta'),
      description: Text(
        'Para ${r.patientName.isNotEmpty ? r.patientName : r.patientId}. La conclusión queda '
        'en el expediente y ya no se edita. Al cerrar termina tu acceso.',
      ),
      constraints: const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _ready ? () => Navigator.of(context).pop(_conclusion.text.trim()) : null,
          child: const Text('Cerrar'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: ShadTextarea(
          controller: _conclusion,
          placeholder: const Text('Conclusión (10 caracteres o más)'),
          minHeight: 120,
          onChanged: (_) => setState(() {}),
        ),
      ),
    );
  }
}

/// Pide la interconsulta con el diálogo y avisa el resultado. Devuelve true si se creó.
Future<bool> requestReferral(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  required String patientName,
  required List<Doctor> doctors,
}) async {
  final input = await showRequestReferralSheet(context, patientName: patientName, doctors: doctors);
  if (input == null || !context.mounted) return false;
  final result = await serviceLocator<TelemedicineRepository>().create(
    organizationId,
    patientId,
    receiverUserId: input.receiverUserId,
    reason: input.reason,
    scope: input.scope,
    days: input.days,
    idempotencyKey: IdempotencyKey.generate(),
  );
  if (!context.mounted) return false;
  switch (result) {
    case Success():
      final to = doctors.where((d) => d.userId == input.receiverUserId).firstOrNull;
      showUiToast(
        context,
        to == null ? 'Interconsulta enviada' : 'Interconsulta enviada a ${to.label}',
        subtitle: 'Te avisaremos cuando la acepte o la rechace.',
        icon: Icons.send_outlined,
      );
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}
