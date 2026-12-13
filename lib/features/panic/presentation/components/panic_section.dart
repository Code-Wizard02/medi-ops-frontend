import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/panic_models.dart';
import '../../infrastructure/panic_repository.dart';
import 'panic_widgets.dart';

/// Botón de pánico del paciente o de su representado (HU-041).
///
/// [patientId] null es el propio expediente; con un patientId es un representado y el
/// servidor exige `raisePanicAlert` para activar (o `receiveNotifications` para ver).
/// Si la API dice que no hay representación, la sección no se muestra.
class PanicSection extends StatefulWidget {
  const PanicSection({super.key, this.patientId, this.compact = false});

  final String? patientId;

  /// Versión del inicio: una fila con «Pedir ayuda» y la última alerta, aparte de lo demás.
  final bool compact;

  @override
  State<PanicSection> createState() => _PanicSectionState();
}

class _PanicSectionState extends State<PanicSection> {
  final _repo = serviceLocator<PanicRepository>();
  late Future<AppResult<SubjectPanic>> _future = _load();
  bool _sending = false;
  SubjectPanic? _last;

  Future<AppResult<SubjectPanic>> _load() => _repo.forSubject(patientId: widget.patientId);

  Future<void> _raise(SubjectPanic subject) async {
    final request = await PanicConfirmDialog.show(
      context,
      organizations: subject.organizations,
      patientName: widget.patientId == null ? null : subject.patientName,
      disclaimer: subject.disclaimer,
    );
    if (request == null || !mounted) return;
    setState(() => _sending = true);
    final result = await _repo.raise(
      request.organizationId,
      message: request.message,
      patientId: widget.patientId,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _future = _load();
    });
    switch (result) {
      case Success(value: final outcome):
        await PanicResultDialog.show(context, outcome);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppResult<SubjectPanic>>(
      future: _future,
      builder: (context, snapshot) {
        // Al recargar tras activar, se sigue mostrando lo último que se leyó.
        final card = widget.compact ? _compactCard : _card;
        if (snapshot.connectionState != ConnectionState.done) {
          return _last == null ? const SizedBox.shrink() : card(context, _last!);
        }
        if (snapshot.data case Success(value: final subject)) {
          _last = subject;
          return card(context, subject);
        }
        return const SizedBox.shrink();
      },
    );
  }

  Widget _compactCard(BuildContext context, SubjectPanic subject) {
    final ui = context.ui;
    final c = ui.colors;
    final last = subject.alerts.firstOrNull;
    final canRaise = subject.canRaise && subject.organizations.isNotEmpty;
    final lastTone = switch (last?.status) {
      'OPEN' => UiTone.error,
      'ACKNOWLEDGED' => UiTone.info,
      _ => UiTone.neutral,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: UiTone.error.container(c),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Sobre el fondo rojo suave, la caja va en superficie para que se distinga.
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.emergency_share_outlined, size: 20, color: c.danger),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.patientId == null
                          ? '¿Necesitas ayuda ahora?'
                          : '¿${subject.patientName} necesita ayuda?',
                      style: ui.text.item.copyWith(fontSize: 15),
                    ),
                    Text(
                      canRaise || subject.organizations.isNotEmpty
                          ? 'Avisamos a tu clínica. Si es grave, llama al 911.'
                          : 'Si es grave, llama al 911.',
                      style: ui.text.support.copyWith(fontSize: 12.5, color: uiBodyText(c)),
                    ),
                  ],
                ),
              ),
              if (canRaise) ...[
                const SizedBox(width: 10),
                UiButton(
                  label: 'Pedir ayuda',
                  variant: UiButtonVariant.danger,
                  size: UiButtonSize.sm,
                  loading: _sending,
                  onPressed: _sending ? null : () => _raise(subject),
                ),
              ],
            ],
          ),
          if (last != null)
            Padding(
              padding: const EdgeInsets.only(top: 10, left: 52),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Última: ${formatPanicShort(last.createdAt)} ·', style: ui.text.meta),
                  UiStatusChip(panicStatusLabels[last.status] ?? last.status, tone: lastTone),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, SubjectPanic subject) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final recent = subject.alerts.take(3).toList();
    final canRaise = subject.canRaise && subject.organizations.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.35),
        border: Border.all(color: colors.error.withValues(alpha: 0.4)),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.siren, size: 20, color: colors.error),
              AppDimensions.hGap8,
              Expanded(
                child: Text(
                  widget.patientId == null
                      ? 'Botón de pánico'
                      : 'Botón de pánico de ${subject.patientName}',
                  style: AppTypography.labelLarge(context),
                ),
              ),
            ],
          ),
          AppDimensions.gap8,
          Text(subject.disclaimer, style: AppTypography.bodySmall(context)),
          AppDimensions.gap12,
          if (canRaise)
            Align(
              alignment: Alignment.centerLeft,
              child: ShadButton.destructive(
                onPressed: _sending ? null : () => _raise(subject),
                leading: _sending
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.siren, size: 16),
                child: const Text('Pedir ayuda'),
              ),
            )
          else
            Text(
              subject.organizations.isEmpty
                  ? 'No hay una organización activa a la cual enviar la alerta.'
                  : 'Puedes ver las alertas, pero no activarlas: hace falta el permiso '
                        '«Activar botón de pánico».',
              style: muted,
            ),
          if (recent.isNotEmpty) ...[
            AppDimensions.gap16,
            Text('Alertas recientes', style: AppTypography.labelMedium(context)),
            AppDimensions.gap8,
            for (final a in recent) SubjectAlertTile(alert: a),
          ],
        ],
      ),
    );
  }
}

/// Lo que se envía al confirmar: a qué organización y un mensaje opcional.
class PanicRequest {
  const PanicRequest(this.organizationId, this.message);

  final String organizationId;
  final String message;
}

/// Confirmación antes de activar (HU-041): advierte que no sustituye al 911.
class PanicConfirmDialog extends StatefulWidget {
  const PanicConfirmDialog({
    super.key,
    required this.organizations,
    required this.disclaimer,
    this.patientName,
  });

  final List<(String, String)> organizations;
  final String disclaimer;
  final String? patientName;

  static Future<PanicRequest?> show(
    BuildContext context, {
    required List<(String, String)> organizations,
    required String disclaimer,
    String? patientName,
  }) => showShadDialog<PanicRequest>(
    context: context,
    builder: (_) => PanicConfirmDialog(
      organizations: organizations,
      disclaimer: disclaimer,
      patientName: patientName,
    ),
  );

  @override
  State<PanicConfirmDialog> createState() => _PanicConfirmDialogState();
}

class _PanicConfirmDialogState extends State<PanicConfirmDialog> {
  late String _org = widget.organizations.first.$1;
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  String _name(String id) {
    final name = widget.organizations.firstWhere((o) => o.$1 == id).$2;
    return name.isEmpty ? 'Organización' : name;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: const Text('¿Pedir ayuda?'),
      description: Text(
        widget.patientName == null
            ? 'Se enviará una alerta al personal de la organización que elijas.'
            : 'Se enviará una alerta por ${widget.patientName} al personal de la organización '
                  'que elijas.',
      ),
      constraints: const BoxConstraints(maxWidth: 520),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton.destructive(
          onPressed: () => Navigator.of(context).pop(PanicRequest(_org, _message.text)),
          child: const Text('Enviar alerta'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space12),
              decoration: BoxDecoration(
                color: colors.errorContainer.withValues(alpha: 0.5),
                borderRadius: AppDimensions.borderRadiusMd,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.phoneCall, size: 18, color: colors.error),
                  AppDimensions.hGap8,
                  Expanded(child: Text(widget.disclaimer, style: AppTypography.bodySmall(context))),
                ],
              ),
            ),
            AppDimensions.gap16,
            if (widget.organizations.length > 1) ...[
              const Text('Organización'),
              AppDimensions.gap8,
              ShadSelect<String>(
                initialValue: _org,
                minWidth: 280,
                options: [
                  for (final (id, name) in widget.organizations)
                    ShadOption(value: id, child: Text(name.isEmpty ? id : name)),
                ],
                selectedOptionBuilder: (context, v) => Text(_name(v)),
                onChanged: (v) => setState(() => _org = v ?? _org),
              ),
              AppDimensions.gap12,
            ] else ...[
              Text('Se enviará a ${_name(_org)}.', style: AppTypography.bodyMedium(context)),
              AppDimensions.gap12,
            ],
            ShadTextarea(
              controller: _message,
              placeholder: const Text('¿Qué está pasando? (opcional)'),
              maxLength: 280,
              minHeight: 64,
            ),
          ],
        ),
      ),
    );
  }
}

/// Resultado de activar. Un reintento en la ventana se dice tal cual (HU-041), y nunca
/// se afirma que la ayuda está en camino: sólo que el personal la verá.
class PanicResultDialog extends StatelessWidget {
  const PanicResultDialog({super.key, required this.outcome});

  final RaiseOutcome outcome;

  static Future<void> show(BuildContext context, RaiseOutcome outcome) => showShadDialog<void>(
    context: context,
    builder: (_) => PanicResultDialog(outcome: outcome),
  );

  @override
  Widget build(BuildContext context) {
    final a = outcome.alert;
    final org = a.organizationName.isEmpty ? 'la organización' : a.organizationName;
    final muted = AppTypography.bodySmall(context).copyWith(color: AppColors.of(context).textMuted);
    return ShadDialog(
      title: Text(outcome.duplicate ? 'Ya hay una alerta abierta' : 'Alerta registrada'),
      description: Text(
        outcome.duplicate
            ? 'Ya habías pedido ayuda a $org el ${formatPanicTime(a.createdAt)} y la alerta '
                  'sigue ${panicStatusLabels[a.status]?.toLowerCase() ?? a.status}. No se creó '
                  'otra: registramos este nuevo intento (${a.retries}).'
            : 'La alerta llegó a la bandeja del personal de $org. Eso no garantiza que te '
                  'atiendan de inmediato.',
      ),
      constraints: const BoxConstraints(maxWidth: 480),
      actions: [
        ShadButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Entendido')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(outcome.disclaimer, style: AppTypography.bodyMedium(context)),
            AppDimensions.gap8,
            Text(
              'Se enviarán avisos por correo o WhatsApp a tus tutores y contactos configurados '
              'según sus preferencias. El envío es informativo y no sustituye al 911.',
              style: muted,
            ),
          ],
        ),
      ),
    );
  }
}
