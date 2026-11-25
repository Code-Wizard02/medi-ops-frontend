import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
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
import '../../../patients/presentation/components/patient_dialogs.dart'
    show toast;
import '../../../scheduling/domain/scheduling_models.dart' show Appointment;
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';

/// Construye una URL de retorno permitida en Web para Stripe Checkout / Connect.
/// En plataformas no web (o tests con `file://`) devuelve `null` para usar el valor
/// configurado en el servidor (`UrlFrontend`).
String? buildWebReturnUrl(String hashPath) {
  if (!kIsWeb) return null;
  final base = Uri.base;
  if (base.scheme != 'http' && base.scheme != 'https') return null;
  final normalized = hashPath.startsWith('/') ? hashPath : '/$hashPath';
  return '${base.origin}/#$normalized';
}

class PaymentStatusBadge extends StatelessWidget {
  const PaymentStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) =
        paymentStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

class PaymentSettingsStatusBadge extends StatelessWidget {
  const PaymentSettingsStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) =
        paymentSettingsStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

class RefundStatusBadge extends StatelessWidget {
  const RefundStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) =
        refundStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

/// Contenedor estándar de sección para la Épica 11.
class PaymentSectionCard extends StatelessWidget {
  const PaymentSectionCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.icon = LucideIcons.creditCard,
    this.action,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(
                child: Text(title, style: AppTypography.labelLarge(context)),
              ),
              ?action,
            ],
          ),
          if (subtitle != null) ...[
            AppDimensions.gap4,
            Text(
              subtitle!,
              style: AppTypography.bodySmall(
                context,
              ).copyWith(color: colors.textMuted),
            ),
          ],
          AppDimensions.gap12,
          child,
        ],
      ),
    );
  }
}

/// Fila resumida de un pago en listados (sin datos de tarjeta ni PHI clínico, D-17).
class PaymentSummaryTile extends StatelessWidget {
  const PaymentSummaryTile({
    super.key,
    required this.payment,
    this.onTap,
    this.trailing,
  });

  final PaymentView payment;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    final p = payment;
    final metaParts = [
      if (p.appointmentId.isNotEmpty) 'Cita ${p.appointmentId}',
      if (p.provider.isNotEmpty) p.provider.toUpperCase(),
      formatPaymentTimestamp(p.confirmedAt ?? p.createdAt),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadiusMd,
          child: Container(
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border.all(color: colors.border),
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppDimensions.space8,
                        runSpacing: AppDimensions.space4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            p.formattedAmount,
                            style: AppTypography.labelLarge(context),
                          ),
                          PaymentStatusBadge(p.status),
                        ],
                      ),
                      AppDimensions.gap4,
                      Text(metaParts.join(' · '), style: muted),
                      if (p.refundedAmountMinor > 0) ...[
                        AppDimensions.gap4,
                        Text(
                          'Reembolsado: ${p.formattedRefunded}',
                          style: muted.copyWith(color: colors.info),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  AppDimensions.hGap8,
                  trailing!,
                ] else if (onTap != null)
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: colors.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Abre el `checkoutUrl` (o la pantalla local de mock checkout) y dirige al flujo de
/// verificación contra el servidor (HU-056, D-18).
Future<void> openCheckoutFlow(
  BuildContext context, {
  required PaymentCheckoutResult checkout,
  String? appointmentId,
  String? patientId,
}) async {
  final url = checkout.checkoutUrl.trim();
  final paymentId = checkout.payment.paymentId;

  if (url.isNotEmpty && isMockCheckoutUrl(url)) {
    final location = buildMockCheckoutLocation(
      url,
      fallbackPaymentId: paymentId,
      appointmentId: appointmentId ?? checkout.payment.appointmentId,
      patientId: patientId,
    );
    context.push(location);
    return;
  }

  if (url.isNotEmpty) {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
      if (!launched && context.mounted) {
        toast(
          context,
          'No se pudo abrir la pasarela de pago. Intenta nuevamente.',
          error: true,
        );
        return;
      }
    }
  }

  if (!context.mounted) return;
  final resultUri = Uri(
    path: '/pagos/resultado',
    queryParameters: {
      if (paymentId.isNotEmpty) 'paymentId': paymentId,
      if ((appointmentId ?? checkout.payment.appointmentId).isNotEmpty)
        'appointmentId': appointmentId ?? checkout.payment.appointmentId,
      if (patientId != null && patientId.isNotEmpty) 'patientId': patientId,
    },
  );
  context.push(resultUri.toString());
}

/// Botón «Pagar cita» reutilizable para citas `PENDING_PAYMENT` del paciente o tutor
/// (HU-055, HU-056, HU-058).
class SubjectPayAppointmentButton extends StatefulWidget {
  const SubjectPayAppointmentButton({
    super.key,
    required this.appointment,
    this.patientId,
    this.onRefresh,
  });

  final Appointment appointment;
  final String? patientId;
  final VoidCallback? onRefresh;

  @override
  State<SubjectPayAppointmentButton> createState() =>
      _SubjectPayAppointmentButtonState();
}

class _SubjectPayAppointmentButtonState
    extends State<SubjectPayAppointmentButton> {
  final _repo = serviceLocator<PaymentsRepository>();
  bool _busy = false;

  Future<void> _pay() async {
    if (_busy) return;
    setState(() => _busy = true);

    final idempotencyKey = IdempotencyKey.generate();
    final baseQuery = Uri(
      queryParameters: {
        'appointmentId': widget.appointment.appointmentId,
        if (widget.patientId != null) 'patientId': widget.patientId!,
      },
    ).query;
    final returnPath = '/pagos/resultado?$baseQuery';
    final returnUrl = buildWebReturnUrl(returnPath);

    final result = await _repo.createSubjectAppointmentPayment(
      widget.appointment.appointmentId,
      patientId: widget.patientId,
      idempotencyKey: idempotencyKey,
      successUrl: returnUrl,
      cancelUrl: returnUrl,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case Success(value: final checkout):
        await openCheckoutFlow(
          context,
          checkout: checkout,
          appointmentId: widget.appointment.appointmentId,
          patientId: widget.patientId,
        );
        widget.onRefresh?.call();
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.appointment.status != 'PENDING_PAYMENT') {
      return const SizedBox.shrink();
    }
    return ShadButton(
      size: ShadButtonSize.sm,
      leading: const Icon(LucideIcons.creditCard, size: 14),
      onPressed: _busy ? null : _pay,
      child: Text(_busy ? 'Abriendo…' : 'Pagar cita'),
    );
  }
}

/// Panel de cobro dentro del detalle de cita del personal (AP-109, AP-112, HU-055..058).
class StaffAppointmentPaymentPanel extends StatefulWidget {
  const StaffAppointmentPaymentPanel({
    super.key,
    required this.organizationId,
    required this.appointment,
    required this.canInitiate,
  });

  final String organizationId;
  final Appointment appointment;
  final bool canInitiate;

  @override
  State<StaffAppointmentPaymentPanel> createState() =>
      _StaffAppointmentPaymentPanelState();
}

class _StaffAppointmentPaymentPanelState
    extends State<StaffAppointmentPaymentPanel> {
  final _repo = serviceLocator<PaymentsRepository>();
  List<PaymentView>? _payments;
  String? _error;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.orgAppointmentPayments(
      widget.organizationId,
      widget.appointment.appointmentId,
    );
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final list):
          _payments = list;
          _error = null;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _initiate() async {
    if (_creating) return;
    setState(() => _creating = true);
    final returnUrl = buildWebReturnUrl(
      '/pagos/resultado?appointmentId=${widget.appointment.appointmentId}',
    );
    final result = await _repo.createOrgAppointmentPayment(
      widget.organizationId,
      widget.appointment.appointmentId,
      idempotencyKey: IdempotencyKey.generate(),
      successUrl: returnUrl,
      cancelUrl: returnUrl,
    );
    if (!mounted) return;
    setState(() => _creating = false);

    switch (result) {
      case Success(value: final checkout):
        toast(context, 'Sesión de cobro generada.');
        await _load();
        if (!mounted) return;
        await openCheckoutFlow(
          context,
          checkout: checkout,
          appointmentId: widget.appointment.appointmentId,
        );
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    final a = widget.appointment;

    return Container(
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
              Icon(LucideIcons.creditCard, size: 16, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(
                child: Text(
                  'Cobro electrónico',
                  style: AppTypography.labelMedium(context),
                ),
              ),
              if (a.status == 'PENDING_PAYMENT' && widget.canInitiate)
                ShadButton(
                  size: ShadButtonSize.sm,
                  leading: const Icon(LucideIcons.externalLink, size: 14),
                  onPressed: _creating ? null : _initiate,
                  child: Text(_creating ? 'Generando…' : 'Iniciar cobro'),
                ),
            ],
          ),
          AppDimensions.gap8,
          if (_error != null)
            Text(_error!, style: muted)
          else if (_payments == null)
            const Padding(
              padding: EdgeInsets.all(AppDimensions.space8),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_payments!.isEmpty)
            Text(
              a.status == 'PENDING_PAYMENT'
                  ? 'Aún no hay intentos de cobro registrados para esta cita.'
                  : 'Sin pagos registrados para esta cita.',
              style: muted,
            )
          else
            for (final p in _payments!)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDimensions.space4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${p.formattedAmount} · ${formatPaymentTimestamp(p.confirmedAt ?? p.createdAt)}',
                        style: AppTypography.bodySmall(context),
                      ),
                    ),
                    PaymentStatusBadge(p.status),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Modal de detalle de pago con eventos inmutables, reembolsos y acción de reembolso
/// (AP-111, AP-118, HU-058, HU-059).
class PaymentDetailDialog extends StatefulWidget {
  const PaymentDetailDialog({
    super.key,
    required this.paymentId,
    required this.loadDetail,
    this.organizationId,
    this.canRefund = false,
  });

  final String paymentId;
  final Future<AppResult<PaymentDetail>> Function() loadDetail;
  final String? organizationId;
  final bool canRefund;

  static Future<bool> show(
    BuildContext context, {
    required String paymentId,
    required Future<AppResult<PaymentDetail>> Function() loadDetail,
    String? organizationId,
    bool canRefund = false,
  }) async {
    final changed = await showShadDialog<bool>(
      context: context,
      builder: (_) => PaymentDetailDialog(
        paymentId: paymentId,
        loadDetail: loadDetail,
        organizationId: organizationId,
        canRefund: canRefund,
      ),
    );
    return changed ?? false;
  }

  @override
  State<PaymentDetailDialog> createState() => _PaymentDetailDialogState();
}

class _PaymentDetailDialogState extends State<PaymentDetailDialog> {
  final _repo = serviceLocator<PaymentsRepository>();
  PaymentDetail? _detail;
  String? _error;
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await widget.loadDetail();
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final detail):
          _detail = detail;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _requestRefund(PaymentView payment) async {
    final org = widget.organizationId;
    if (org == null) return;
    final input = await RefundRequestDialog.show(context, payment: payment);
    if (input == null || !mounted) return;

    final result = await _repo.createRefund(
      org,
      payment.paymentId,
      amountMinor: input.amountMinor,
      reason: input.reason,
      idempotencyKey: input.idempotencyKey,
    );
    if (!mounted) return;
    switch (result) {
      case Success():
        _changed = true;
        toast(
          context,
          'Reembolso solicitado. El pago cambiará a Reembolsado cuando el proveedor lo confirme.',
        );
        await _load();
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    final detail = _detail;
    final p = detail?.payment;

    return ShadDialog(
      title: const Text('Detalle del pago'),
      description: Text('Referencia ${widget.paymentId}'),
      constraints: const BoxConstraints(maxWidth: 600),
      actions: [
        if (widget.canRefund &&
            widget.organizationId != null &&
            p != null &&
            p.canRefund)
          ShadButton.destructive(
            onPressed: () => _requestRefund(p),
            child: const Text('Solicitar reembolso'),
          ),
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(_changed),
          child: const Text('Cerrar'),
        ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 500),
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(AppDimensions.space24),
                child: Center(child: CircularProgressIndicator()),
              )
            : _error != null
            ? Text(_error!, style: muted.copyWith(color: colors.error))
            : detail == null
            ? const SizedBox.shrink()
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            detail.payment.formattedAmount,
                            style: AppTypography.heading3(context),
                          ),
                        ),
                        PaymentStatusBadge(detail.payment.status),
                      ],
                    ),
                    AppDimensions.gap8,
                    _MetaLine('Cita', detail.payment.appointmentId),
                    _MetaLine(
                      'Proveedor',
                      detail.payment.provider.isEmpty
                          ? '—'
                          : detail.payment.provider.toUpperCase(),
                    ),
                    _MetaLine(
                      'Creado',
                      formatPaymentTimestamp(detail.payment.createdAt),
                    ),
                    if (detail.payment.confirmedAt != null)
                      _MetaLine(
                        'Confirmado',
                        formatPaymentTimestamp(detail.payment.confirmedAt),
                      ),
                    if (detail.payment.refundedAmountMinor > 0)
                      _MetaLine(
                        'Monto reembolsado',
                        detail.payment.formattedRefunded,
                      ),
                    AppDimensions.gap16,
                    Text(
                      'Reembolsos (${detail.refunds.length})',
                      style: AppTypography.labelMedium(context),
                    ),
                    AppDimensions.gap8,
                    if (detail.refunds.isEmpty)
                      Text('Sin reembolsos registrados.', style: muted)
                    else
                      for (final r in detail.refunds)
                        Container(
                          margin: const EdgeInsets.only(
                            bottom: AppDimensions.space8,
                          ),
                          padding: const EdgeInsets.all(AppDimensions.space12),
                          decoration: BoxDecoration(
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
                                      r.formattedAmount,
                                      style: AppTypography.labelMedium(context),
                                    ),
                                  ),
                                  RefundStatusBadge(r.status),
                                ],
                              ),
                              AppDimensions.gap4,
                              Text('Motivo: ${r.reason}', style: muted),
                              Text(
                                formatPaymentTimestamp(r.createdAt),
                                style: AppTypography.caption(
                                  context,
                                ).copyWith(color: colors.textMuted),
                              ),
                            ],
                          ),
                        ),
                    AppDimensions.gap16,
                    Text(
                      'Historial inmutable (${detail.events.length})',
                      style: AppTypography.labelMedium(context),
                    ),
                    AppDimensions.gap8,
                    if (detail.events.isEmpty)
                      Text('Sin eventos registrados.', style: muted)
                    else
                      for (final e in detail.events)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: AppDimensions.space8,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Icon(
                                  Icons.circle,
                                  size: 8,
                                  color: colors.primary,
                                ),
                              ),
                              AppDimensions.hGap8,
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${paymentEventLabel(e.type)} · ${formatPaymentTimestamp(e.occurredAt)}',
                                      style: AppTypography.labelMedium(context),
                                    ),
                                    if (e.actorLabel.isNotEmpty)
                                      Text('Por ${e.actorLabel}', style: muted),
                                    if ((e.detail ?? '').isNotEmpty)
                                      Text(e.detail!, style: muted),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space4),
      child: Row(
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: AppTypography.bodySmall(
                context,
              ).copyWith(color: colors.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: AppTypography.bodySmall(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// Entrada validada para solicitar un reembolso (HU-059, AP-118).
class RefundInput {
  const RefundInput({
    this.amountMinor,
    required this.reason,
    required this.idempotencyKey,
  });

  /// `null` indica reembolso total del saldo restante.
  final int? amountMinor;
  final String reason;
  final String idempotencyKey;
}

class RefundRequestDialog extends StatefulWidget {
  const RefundRequestDialog({super.key, required this.payment});

  final PaymentView payment;

  static Future<RefundInput?> show(
    BuildContext context, {
    required PaymentView payment,
  }) => showShadDialog<RefundInput>(
    context: context,
    builder: (_) => RefundRequestDialog(payment: payment),
  );

  @override
  State<RefundRequestDialog> createState() => _RefundRequestDialogState();
}

class _RefundRequestDialogState extends State<RefundRequestDialog> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _idempotencyKey = IdempotencyKey.generate();
  bool _partial = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason.text.trim();
    if (reason.length < 5 || reason.length > 500) {
      setState(() => _error = 'El motivo debe tener entre 5 y 500 caracteres.');
      return;
    }

    int? amountMinor;
    if (_partial) {
      final parsed = parseMajorToMinor(_amount.text);
      if (parsed == null) {
        setState(() => _error = 'Ingresa un monto válido (p. ej. 250.00).');
        return;
      }
      if (parsed > widget.payment.refundableMinor) {
        setState(
          () => _error =
              'El monto supera el saldo reembolsable (${formatMoneyMinor(widget.payment.refundableMinor, widget.payment.currency)}).',
        );
        return;
      }
      amountMinor = parsed;
    }

    Navigator.of(context).pop(
      RefundInput(
        amountMinor: amountMinor,
        reason: reason,
        idempotencyKey: _idempotencyKey,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    final p = widget.payment;

    return ShadDialog(
      title: const Text('Solicitar reembolso'),
      description: Text(
        'Saldo reembolsable: ${formatMoneyMinor(p.refundableMinor, p.currency)}.',
      ),
      constraints: const BoxConstraints(maxWidth: 480),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton.destructive(
          onPressed: _submit,
          child: const Text('Solicitar reembolso'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              UiPill(
                label: 'Reembolso total',
                selected: !_partial,
                onPressed: () => setState(() {
                  _partial = false;
                  _error = null;
                }),
              ),
              UiPill(
                label: 'Reembolso parcial',
                selected: _partial,
                onPressed: () => setState(() {
                  _partial = true;
                  _error = null;
                }),
              ),
            ],
          ),
          if (_partial) ...[
            AppDimensions.gap12,
            ShadInput(
              controller: _amount,
              placeholder: const Text('Monto a reembolsar (ej. 250.00)'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              leading: const Text('\$'),
              trailing: Text(p.currency),
              onChanged: (_) => setState(() => _error = null),
            ),
          ],
          AppDimensions.gap12,
          ShadInput(
            controller: _reason,
            placeholder: const Text('Motivo del reembolso (5 a 500 caracteres)'),
            maxLines: 3,
            onChanged: (_) => setState(() => _error = null),
          ),
          AppDimensions.gap12,
          Container(
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              color: colors.warningContainer.withValues(alpha: 0.4),
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            child: Text(
              'El estado del pago permanecerá en Confirmado hasta que el webhook firmado '
              'del proveedor confirme el reembolso (REFUNDED). Esta solicitud queda auditada.',
              style: muted,
            ),
          ),
          if (_error != null) ...[
            AppDimensions.gap8,
            Text(_error!, style: muted.copyWith(color: colors.error)),
          ],
        ],
      ),
    );
  }
}

/// Diálogo para conciliación manual con motivo obligatorio (5..500 chars, HU-060).
Future<String?> askReconcileReason(
  BuildContext context, {
  required String paymentId,
  String? appointmentId,
}) {
  final controller = TextEditingController();
  String? error;
  return showShadDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final colors = AppColors.of(dialogContext);
        final muted = AppTypography.bodySmall(
          dialogContext,
        ).copyWith(color: colors.textMuted);
        return ShadDialog(
          title: const Text('Conciliar pago'),
          description: Text(
            'Pago $paymentId'
            '${(appointmentId ?? '').isNotEmpty ? ' · Cita $appointmentId' : ''}',
          ),
          constraints: const BoxConstraints(maxWidth: 480),
          actions: [
            ShadButton.outline(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            ShadButton(
              onPressed: () {
                final text = controller.text.trim();
                if (text.length < 5 || text.length > 500) {
                  setState(
                    () => error =
                        'El motivo debe tener entre 5 y 500 caracteres.',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(text);
              },
              child: const Text('Ejecutar conciliación'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ShadInput(
                controller: controller,
                placeholder: const Text(
                  'Motivo operativo de la conciliación (obligatorio)',
                ),
                maxLines: 3,
                onChanged: (_) => setState(() => error = null),
              ),
              AppDimensions.gap8,
              Text(
                'La conciliación sincroniza el estado entre el pago y la cita; nunca '
                'realiza un nuevo cargo al paciente y queda registrada en auditoría.',
                style: muted,
              ),
              if (error != null) ...[
                AppDimensions.gap8,
                Text(error!, style: muted.copyWith(color: colors.error)),
              ],
            ],
          ),
        );
      },
    ),
  );
}
