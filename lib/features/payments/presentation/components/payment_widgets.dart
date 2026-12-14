import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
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
    final (label, type) = paymentStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

class PaymentSettingsStatusBadge extends StatelessWidget {
  const PaymentSettingsStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) = paymentSettingsStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

class RefundStatusBadge extends StatelessWidget {
  const RefundStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) = refundStatusLabels[status] ?? (status, StatusType.neutral);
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
              Expanded(child: Text(title, style: AppTypography.labelLarge(context))),
              ?action,
            ],
          ),
          if (subtitle != null) ...[
            AppDimensions.gap4,
            Text(
              subtitle!,
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
            ),
          ],
          AppDimensions.gap12,
          child,
        ],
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
        toast(context, 'No se pudo abrir la pasarela de pago. Intenta nuevamente.', error: true);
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

/// Inicia el pago en línea de una cita `PENDING_PAYMENT` del paciente o del tutor y abre la
/// pasarela; al volver, `/pagos/resultado` consulta el estado real (HU-055, HU-056, HU-058).
Future<void> startAppointmentPayment(
  BuildContext context,
  Appointment appointment, {
  String? patientId,
}) async {
  final repo = serviceLocator<PaymentsRepository>();
  final query = Uri(
    queryParameters: {'appointmentId': appointment.appointmentId, 'patientId': ?patientId},
  ).query;
  final returnUrl = buildWebReturnUrl('/pagos/resultado?$query');
  final result = await repo.createSubjectAppointmentPayment(
    appointment.appointmentId,
    patientId: patientId,
    idempotencyKey: IdempotencyKey.generate(),
    successUrl: returnUrl,
    cancelUrl: returnUrl,
  );
  if (!context.mounted) return;
  switch (result) {
    case Success(value: final checkout):
      await openCheckoutFlow(
        context,
        checkout: checkout,
        appointmentId: appointment.appointmentId,
        patientId: patientId,
      );
    case FailureResult(failure: final f):
      showUiToast(
        context,
        'No pudimos abrir el pago',
        subtitle: f.message,
        icon: Icons.error_outline_rounded,
        accent: context.ui.colors.danger,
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
  State<StaffAppointmentPaymentPanel> createState() => _StaffAppointmentPaymentPanelState();
}

class _StaffAppointmentPaymentPanelState extends State<StaffAppointmentPaymentPanel> {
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
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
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
              Expanded(child: Text('Cobro electrónico', style: AppTypography.labelMedium(context))),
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
