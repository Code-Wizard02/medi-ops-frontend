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
      ShadButton.ghost(
        size: ShadButtonSize.sm,
        onPressed: () async {
          final reason = await askReason(
            context,
            title: 'Rechazar interconsulta',
            description: 'El médico que la pidió verá el motivo.',
            confirm: 'Rechazar',
            destructive: true,
          );
          if (reason == null || !context.mounted) return;
          await run(
            repo.reject(organizationId, r.patientId, r.referralId, reason),
            'Interconsulta rechazada.',
          );
        },
        child: const Text('Rechazar'),
      ),
      ShadButton(
        size: ShadButtonSize.sm,
        onPressed: () => run(
          repo.accept(organizationId, r.patientId, r.referralId),
          'Interconsulta aceptada: puedes consultar el expediente hasta el '
          '${formatMoment(r.expiresAt)}.',
        ),
        child: const Text('Aceptar'),
      ),
    ];
  }
  if (r.isAccepted) {
    return [
      ShadButton(
        size: ShadButtonSize.sm,
        onPressed: () async {
          final conclusion = await CloseReferralDialog.show(context, r);
          if (conclusion == null || !context.mounted) return;
          await run(
            repo.close(organizationId, r.patientId, r.referralId, conclusion),
            'Interconsulta cerrada. La conclusión quedó en el expediente.',
          );
        },
        child: const Text('Cerrar con conclusión'),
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

/// Pedir una segunda opinión a otro médico de la organización (HU-036).
class RequestReferralDialog extends StatefulWidget {
  const RequestReferralDialog({super.key, required this.patientName, required this.doctors});

  final String patientName;
  final List<Doctor> doctors;

  static Future<ReferralInput?> show(
    BuildContext context, {
    required String patientName,
    required List<Doctor> doctors,
  }) => showShadDialog<ReferralInput>(
    context: context,
    builder: (_) => RequestReferralDialog(patientName: patientName, doctors: doctors),
  );

  @override
  State<RequestReferralDialog> createState() => _RequestReferralDialogState();
}

class _RequestReferralDialogState extends State<RequestReferralDialog> {
  final _reason = TextEditingController();
  String? _receiver;
  String _scope = 'NOTAS';
  int _days = 7;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  bool get _ready => _receiver != null && _reason.text.trim().length >= 10;

  @override
  Widget build(BuildContext context) {
    final muted = AppTypography.bodySmall(context).copyWith(color: AppColors.of(context).textMuted);
    return ShadDialog(
      title: const Text('Solicitar interconsulta'),
      description: Text(
        'Para ${widget.patientName}. El médico que elijas no verá nada del expediente hasta '
        'aceptar; con la interconsulta sólo lee, y el acceso termina al cerrarla o al vencer.',
      ),
      constraints: const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _ready
              ? () => Navigator.of(
                  context,
                ).pop(ReferralInput(_receiver!, _reason.text.trim(), _scope, _days))
              : null,
          child: const Text('Solicitar'),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Médico receptor', style: AppTypography.labelMedium(context)),
              AppDimensions.gap4,
              if (widget.doctors.isEmpty)
                Text('No hay otros médicos activos en la organización.', style: muted)
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final d in widget.doctors)
                      UiPill(
                        label: d.label,
                        selected: d.userId == _receiver,
                        onPressed: () => setState(() => _receiver = d.userId),
                      ),
                  ],
                ),
              AppDimensions.gap12,
              Text('Qué puede consultar', style: AppTypography.labelMedium(context)),
              AppDimensions.gap4,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in referralScopeLabels.entries)
                    UiPill(
                      label: s.value,
                      selected: s.key == _scope,
                      onPressed: () => setState(() => _scope = s.key),
                    ),
                ],
              ),
              Text('Nunca más de lo que tu acceso te deja ver.', style: muted),
              AppDimensions.gap12,
              Text('Vigencia', style: AppTypography.labelMedium(context)),
              AppDimensions.gap4,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in const [3, 7, 14, 30])
                    UiPill(
                      label: '$d días',
                      selected: d == _days,
                      onPressed: () => setState(() => _days = d),
                    ),
                ],
              ),
              AppDimensions.gap12,
              ShadTextarea(
                controller: _reason,
                placeholder: const Text('Motivo de la interconsulta (10 caracteres o más)'),
                minHeight: 80,
                onChanged: (_) => setState(() {}),
              ),
              AppDimensions.gap8,
              Text(
                'La conversación y los archivos se comparten por WhatsApp, fuera de la '
                'plataforma.',
                style: muted,
              ),
            ],
          ),
        ),
      ),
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
  final input = await RequestReferralDialog.show(
    context,
    patientName: patientName,
    doctors: doctors,
  );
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
      toast(context, 'Interconsulta solicitada.');
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}
