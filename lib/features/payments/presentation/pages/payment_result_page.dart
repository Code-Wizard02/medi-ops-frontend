import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_alert_banner.dart';
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import '../components/payment_widgets.dart';

/// Pantalla de verificación de resultado de pago (HU-056, HU-058, D-18).
///
/// NUNCA confía en parámetros de retorno de la URL (`?status=success`, `?canceled=1`, etc.)
/// como fuente de verdad: siempre consulta el estado real al servidor (`GET /users/me/payments/{id}`
/// o pagos de la cita) hasta recibir la confirmación procesada por el webhook firmado.
class PaymentResultPage extends StatefulWidget {
  const PaymentResultPage({
    super.key,
    this.paymentId,
    this.appointmentId,
    this.patientId,
  });

  final String? paymentId;
  final String? appointmentId;
  final String? patientId;

  @override
  State<PaymentResultPage> createState() => _PaymentResultPageState();
}

class _PaymentResultPageState extends State<PaymentResultPage> {
  static const _maxPolls = 20;
  static const _pollInterval = Duration(seconds: 3);

  final _repo = serviceLocator<PaymentsRepository>();
  Timer? _timer;
  int _attempts = 0;
  PaymentView? _payment;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkStatus({bool resetAttempts = false}) async {
    _timer?.cancel();
    if (resetAttempts) _attempts = 0;

    final paymentId = widget.paymentId;
    final appointmentId = widget.appointmentId;
    if ((paymentId == null || paymentId.isEmpty) &&
        (appointmentId == null || appointmentId.isEmpty)) {
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = _payment == null;
      _error = null;
    });

    PaymentView? resolved;
    String? err;

    if (paymentId != null && paymentId.isNotEmpty) {
      final result = await _repo.myPaymentDetail(paymentId);
      switch (result) {
        case Success(value: final detail):
          resolved = detail.payment;
        case FailureResult(failure: final f):
          err = f.message;
      }
    } else if (appointmentId != null && appointmentId.isNotEmpty) {
      final result = await _repo.subjectAppointmentPayments(
        appointmentId,
        patientId: widget.patientId,
      );
      switch (result) {
        case Success(value: final list):
          if (list.isNotEmpty) resolved = list.first;
        case FailureResult(failure: final f):
          err = f.message;
      }
    }

    if (!mounted) return;
    _attempts++;
    setState(() {
      _loading = false;
      if (resolved != null) _payment = resolved;
      _error = resolved == null ? err : null;
    });

    final shouldPoll =
        _attempts < _maxPolls &&
        (_payment == null || _payment!.isPending);
    if (shouldPoll) {
      _timer = Timer(_pollInterval, _checkStatus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    final p = _payment;

    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Estado de tu pago', style: AppTypography.heading2(context)),
          AppDimensions.gap4,
          Text(
            'Consultamos directamente al servidor la confirmación firmada del '
            'proveedor de pagos (D-18).',
            style: muted,
          ),
          AppDimensions.gap16,
          const AppAlertBanner.info(
            'Confirmación oficial por webhook: regresar desde la pasarela de pago '
            'no confirma automáticamente la cita. El estado definitivo se actualiza '
            'únicamente cuando el proveedor notifica al servidor mediante webhook firmado.',
          ),
          AppDimensions.gap16,
          if ((widget.paymentId == null || widget.paymentId!.isEmpty) &&
              (widget.appointmentId == null || widget.appointmentId!.isEmpty))
            PaymentSectionCard(
              title: 'Sin referencia de pago',
              icon: LucideIcons.info,
              child: Text(
                'No recibimos una referencia de pago en el enlace. Puedes consultar '
                'el estado real en tu historial de pagos o en tus citas.',
                style: muted,
              ),
            )
          else if (_loading)
            const PaymentSectionCard(
              title: 'Verificando pago…',
              icon: LucideIcons.loader,
              child: Padding(
                padding: EdgeInsets.all(AppDimensions.space16),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (_error != null)
            PaymentSectionCard(
              title: 'No se pudo consultar el pago',
              icon: LucideIcons.alertCircle,
              child: Text(_error!, style: muted.copyWith(color: colors.error)),
            )
          else if (p != null)
            PaymentSectionCard(
              title: _headlineFor(p.status),
              icon: _iconFor(p.status),
              action: PaymentStatusBadge(p.status),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    p.formattedAmount,
                    style: AppTypography.heading3(context),
                  ),
                  AppDimensions.gap8,
                  Text(_messageFor(p.status), style: muted),
                  AppDimensions.gap12,
                  Text(
                    'Pago ${p.paymentId} · Cita ${p.appointmentId}',
                    style: AppTypography.caption(
                      context,
                    ).copyWith(color: colors.textMuted),
                  ),
                  if (p.isPending && _attempts < _maxPolls) ...[
                    AppDimensions.gap12,
                    Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        AppDimensions.hGap8,
                        Expanded(
                          child: Text(
                            'Esperando confirmación del proveedor (intento $_attempts/$_maxPolls)…',
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            )
          else
            PaymentSectionCard(
              title: 'Pago en proceso',
              icon: LucideIcons.clock,
              child: Text(
                'Aún no vemos un pago registrado para esta cita. Pulsa «Volver a '
                'verificar» en unos segundos o revisa tus pagos.',
                style: muted,
              ),
            ),
          AppDimensions.gap16,
          Wrap(
            spacing: AppDimensions.space8,
            runSpacing: AppDimensions.space8,
            children: [
              ShadButton(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.refreshCw, size: 14),
                onPressed: () => _checkStatus(resetAttempts: true),
                child: const Text('Volver a verificar'),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () => context.go('/citas'),
                child: const Text('Ir a mis citas'),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () => context.go('/mis-pagos'),
                child: const Text('Ver mis pagos'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _headlineFor(String status) => switch (status) {
    'SUCCEEDED' => 'Pago confirmado',
    'FAILED' => 'El pago no se completó',
    'CANCELLED' => 'Pago cancelado',
    'REFUNDED' => 'Pago reembolsado',
    _ => 'Verificando confirmación',
  };

  IconData _iconFor(String status) => switch (status) {
    'SUCCEEDED' => LucideIcons.circleCheck,
    'FAILED' => LucideIcons.circleX,
    'CANCELLED' => LucideIcons.ban,
    'REFUNDED' => LucideIcons.rotateCcw,
    _ => LucideIcons.clock,
  };

  String _messageFor(String status) => switch (status) {
    'SUCCEEDED' =>
      'Tu pago fue confirmado por el proveedor y la cita ha quedado confirmada automáticamente.',
    'FAILED' =>
      'El proveedor rechazó o no pudo procesar el cobro. Puedes intentar pagar nuevamente desde tus citas.',
    'CANCELLED' =>
      'La sesión de pago fue cancelada antes de completarse. Puedes iniciar un nuevo intento desde tus citas.',
    'REFUNDED' =>
      'El proveedor confirmó el reembolso de este pago.',
    _ =>
      'El pago sigue pendiente de confirmación por el proveedor. Esta pantalla verifica automáticamente el estado.',
  };
}
