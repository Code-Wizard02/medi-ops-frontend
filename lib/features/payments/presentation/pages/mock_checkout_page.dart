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

/// Pantalla auxiliar de desarrollo cuando `PAYMENT_PROVIDER=mock` devuelve
/// `/#/pagos/mock-checkout?paymentId=...` (HU-055, HU-056, D-18).
class MockCheckoutPage extends StatefulWidget {
  const MockCheckoutPage({
    super.key,
    this.paymentId,
    this.appointmentId,
    this.patientId,
  });

  final String? paymentId;
  final String? appointmentId;
  final String? patientId;

  @override
  State<MockCheckoutPage> createState() => _MockCheckoutPageState();
}

class _MockCheckoutPageState extends State<MockCheckoutPage> {
  final _repo = serviceLocator<PaymentsRepository>();
  PaymentDetail? _detail;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.paymentId;
    if (id == null || id.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _repo.myPaymentDetail(id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final d):
          _detail = d;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  void _goToResult() {
    final uri = Uri(
      path: '/pagos/resultado',
      queryParameters: {
        if ((widget.paymentId ?? '').isNotEmpty) 'paymentId': widget.paymentId!,
        if ((widget.appointmentId ?? '').isNotEmpty)
          'appointmentId': widget.appointmentId!,
        if ((widget.patientId ?? '').isNotEmpty) 'patientId': widget.patientId!,
      },
    );
    context.go(uri.toString());
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    final p = _detail?.payment;

    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Checkout de pruebas (Mock)',
            style: AppTypography.heading2(context),
          ),
          AppDimensions.gap4,
          Text(
            'Entorno local/dev con proveedor simulado. No se realiza ningún cargo real.',
            style: muted,
          ),
          AppDimensions.gap16,
          const AppAlertBanner.warning(
            'Entorno de pruebas local (D-18): el frontend nunca marca el pago como '
            'confirmado por su cuenta. Para completar el flujo local, envía el '
            'webhook firmado al endpoint POST /v1/webhooks/payments/mock con el '
            'evento payment.succeeded y verifica el estado real en la pantalla de '
            'resultado.',
          ),
          AppDimensions.gap16,
          PaymentSectionCard(
            title: 'Sesión de cobro',
            icon: LucideIcons.flaskConical,
            action: p != null ? PaymentStatusBadge(p.status) : null,
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(AppDimensions.space16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _error != null
                ? Text(_error!, style: muted.copyWith(color: colors.error))
                : p == null
                ? Text(
                    'Referencia de pago: ${widget.paymentId ?? 'sin especificar'}.',
                    style: muted,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        p.formattedAmount,
                        style: AppTypography.heading3(context),
                      ),
                      AppDimensions.gap8,
                      Text('Pago: ${p.paymentId}', style: muted),
                      Text('Cita: ${p.appointmentId}', style: muted),
                      Text(
                        'Proveedor: ${p.provider.toUpperCase()}',
                        style: muted,
                      ),
                      Text(
                        'Creado: ${formatPaymentTimestamp(p.createdAt)}',
                        style: muted,
                      ),
                    ],
                  ),
          ),
          AppDimensions.gap16,
          Wrap(
            spacing: AppDimensions.space8,
            runSpacing: AppDimensions.space8,
            children: [
              ShadButton(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.circleCheck, size: 14),
                onPressed: _goToResult,
                child: const Text('Verificar estado del pago'),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.refreshCw, size: 14),
                onPressed: _load,
                child: const Text('Recargar'),
              ),
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                onPressed: () => context.go('/citas'),
                child: const Text('Volver a mis citas'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
