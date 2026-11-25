import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import '../components/payment_widgets.dart';

/// Historial de pagos del usuario autenticado como pagador (HU-058, AP-113, AP-111).
class MyPaymentsPage extends StatefulWidget {
  const MyPaymentsPage({super.key});

  @override
  State<MyPaymentsPage> createState() => _MyPaymentsPageState();
}

class _MyPaymentsPageState extends State<MyPaymentsPage> {
  final _repo = serviceLocator<PaymentsRepository>();
  final List<PaymentView> _items = [];
  String? _nextToken;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _items.clear();
        _nextToken = null;
      });
    } else {
      if (_loadingMore || _nextToken == null) return;
      setState(() => _loadingMore = true);
    }

    final result = await _repo.myPayments(
      nextToken: reset ? null : _nextToken,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.payments);
          _nextToken = page.nextToken;
          _error = null;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _openDetail(PaymentView p) async {
    await PaymentDetailDialog.show(
      context,
      paymentId: p.paymentId,
      loadDetail: () => _repo.myPaymentDetail(p.paymentId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);

    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mis pagos', style: AppTypography.heading2(context)),
                    AppDimensions.gap4,
                    Text(
                      'Pagos realizados por tus citas o las de tus representados. '
                      'MEDI OPS no almacena datos de tu tarjeta; cada cobro va directo '
                      'a la organización médica.',
                      style: muted,
                    ),
                  ],
                ),
              ),
              AppDimensions.hGap8,
              ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.refreshCw, size: 14),
                onPressed: _loading ? null : () => _load(reset: true),
                child: const Text('Actualizar'),
              ),
            ],
          ),
          AppDimensions.gap16,
          PaymentSectionCard(
            title: 'Historial de pagos',
            subtitle: 'Toca un pago para ver sus eventos y reembolsos.',
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(AppDimensions.space24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _error != null
                ? Text(_error!, style: muted.copyWith(color: colors.error))
                : _items.isEmpty
                ? Text(
                    'Aún no tienes pagos registrados.',
                    style: muted,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final p in _items)
                        PaymentSummaryTile(
                          payment: p,
                          onTap: () => _openDetail(p),
                        ),
                      if (_nextToken != null) ...[
                        AppDimensions.gap8,
                        Align(
                          alignment: Alignment.center,
                          child: ShadButton.outline(
                            size: ShadButtonSize.sm,
                            onPressed: _loadingMore
                                ? null
                                : () => _load(reset: false),
                            child: Text(
                              _loadingMore ? 'Cargando…' : 'Cargar más',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
