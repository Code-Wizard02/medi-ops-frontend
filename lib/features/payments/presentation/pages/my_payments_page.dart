import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../scheduling/presentation/components/appointment_widgets.dart' show monthTitle;
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import '../components/patient_payment_widgets.dart';

/// Lo que necesita el recibo en su subpantalla.
class PaymentReceiptArgs {
  const PaymentReceiptArgs(this.payment, this.appointment);

  final PaymentView payment;
  final PaymentAppointment? appointment;
}

/// Mis pagos (HU-058, AP-113, AP-111): por mes, cada uno con su servicio, médico y estado
/// en palabras. En el teléfono el recibo se abre en su subpantalla; en la ventana ancha,
/// a la derecha.
class MyPaymentsPage extends StatefulWidget {
  const MyPaymentsPage({super.key, this.now});

  final DateTime? now;

  @override
  State<MyPaymentsPage> createState() => _MyPaymentsPageState();
}

class _MyPaymentsPageState extends State<MyPaymentsPage> {
  final _repo = serviceLocator<PaymentsRepository>();
  final List<PaymentView> _items = [];
  Map<String, PaymentAppointment> _appointments = const {};
  String? _nextToken;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    loadPaymentAppointments().then((m) {
      if (mounted) setState(() => _appointments = m);
    });
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      if (_loadingMore || _nextToken == null) return;
      setState(() => _loadingMore = true);
    }
    final result = await _repo.myPayments(nextToken: reset ? null : _nextToken);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      switch (result) {
        case Success(value: final page):
          if (reset) _items.clear();
          _items.addAll(page.payments);
          _nextToken = page.nextToken;
          _error = null;
          if (!_items.any((p) => p.paymentId == _selected)) {
            _selected = _items.firstOrNull?.paymentId;
          }
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  void _open(PaymentView p) {
    if (context.uiWide) {
      setState(() => _selected = p.paymentId);
      return;
    }
    context.push(
      '/mis-pagos/pago/${p.paymentId}',
      extra: PaymentReceiptArgs(p, _appointments[p.appointmentId]),
    );
  }

  Widget _list({required bool panel}) {
    final ui = context.ui;
    final byMonth = <String, List<PaymentView>>{};
    for (final p in _items) {
      final at = p.createdAt;
      byMonth.putIfAbsent(at == null ? 'Sin fecha' : monthTitle(at), () => []).add(p);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, MapEntry(key: month, value: list)) in byMonth.entries.indexed) ...[
          if (i > 0) const SizedBox(height: 24),
          UiSection(
            title: month,
            bare: true,
            child: UiCard(
              padding: EdgeInsets.zero,
              clip: true,
              child: UiItemList(
                children: [
                  for (final p in list)
                    PaymentRow(
                      payment: p,
                      appointment: _appointments[p.appointmentId],
                      selected: panel && p.paymentId == _selected,
                      onTap: () => _open(p),
                    ),
                ],
              ),
            ),
          ),
        ],
        if (_nextToken != null) ...[
          const SizedBox(height: 16),
          Center(
            child: UiButton(
              label: _loadingMore ? 'Cargando…' : 'Ver más pagos',
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              loading: _loadingMore,
              onPressed: _loadingMore ? null : () => _load(reset: false),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'MediOps no guarda los datos de tu tarjeta: el cobro lo hace Stripe directo para '
          'tu clínica.',
          style: ui.text.meta,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_error != null) {
      body = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: UiNotice(
          tone: UiTone.error,
          icon: Icons.error_outline_rounded,
          title: 'No pudimos cargar tus pagos',
          body: _error,
          action: UiButton(
            label: 'Reintentar',
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            onPressed: () => _load(reset: true),
          ),
        ),
      );
    } else if (_items.isEmpty) {
      body = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: UiCard(
          child: UiEmptyState(
            icon: Icons.credit_card_rounded,
            title: 'Aún no tienes pagos',
            body: 'Cuando pagues una cita en línea, aquí verás el recibo.',
            action: UiButton(
              label: 'Ver mis citas',
              icon: Icons.event_available_outlined,
              variant: UiButtonVariant.soft,
              size: UiButtonSize.sm,
              onPressed: () => context.go('/citas'),
            ),
          ),
        ),
      );
    } else if (wide) {
      final selected = _items.where((p) => p.paymentId == _selected).firstOrNull;
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _list(panel: true)),
          const SizedBox(width: 32),
          Expanded(
            child: selected == null
                ? const SizedBox.shrink()
                : UiCard(
                    padding: const EdgeInsets.all(22),
                    child: PaymentReceipt(
                      key: ValueKey(selected.paymentId),
                      payment: selected,
                      appointment: _appointments[selected.appointmentId],
                      now: widget.now,
                    ),
                  ),
          ),
        ],
      );
    } else {
      body = _list(panel: false);
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          UiScreenHeader(
            title: 'Mis pagos',
            subtitle: 'Los tuyos y los de quienes representas.',
            titleSize: wide ? 28 : 24,
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 4, pad, 0),
            child: Align(alignment: Alignment.topLeft, child: body),
          ),
        ],
      ),
    );
  }
}

/// El recibo de un pago a pantalla completa en el teléfono.
class PaymentReceiptPage extends StatefulWidget {
  const PaymentReceiptPage({super.key, required this.paymentId, this.args});

  final String paymentId;
  final PaymentReceiptArgs? args;

  @override
  State<PaymentReceiptPage> createState() => _PaymentReceiptPageState();
}

class _PaymentReceiptPageState extends State<PaymentReceiptPage> {
  late PaymentView? _payment = widget.args?.payment;
  late PaymentAppointment? _appointment = widget.args?.appointment;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Al recargar la página no hay args: se busca el pago y su cita.
    if (_payment == null) _recover();
  }

  Future<void> _recover() async {
    final result = await serviceLocator<PaymentsRepository>().myPaymentDetail(widget.paymentId);
    if (!mounted) return;
    switch (result) {
      case Success(value: final d):
        setState(() => _payment = d.payment);
        final appointments = await loadPaymentAppointments();
        if (mounted) setState(() => _appointment = appointments[d.payment.appointmentId]);
      case FailureResult(failure: final f):
        setState(() => _error = f.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.uiPagePad;
    final p = _payment;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Pago',
          subtitle: p == null ? null : paymentConcept(_appointment),
          backLabel: 'Mis pagos',
          onBack: () => context.canPop() ? context.pop() : context.go('/mis-pagos'),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: p != null
                  ? PaymentReceipt(payment: p, appointment: _appointment)
                  : _error != null
                  ? UiNotice(
                      tone: UiTone.error,
                      icon: Icons.error_outline_rounded,
                      title: 'No pudimos cargar el pago',
                      body: _error,
                    )
                  : const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
