import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../scheduling/domain/scheduling_models.dart' show Appointment;
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../scheduling/presentation/components/appointment_widgets.dart';
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import '../components/payment_widgets.dart' show startAppointmentPayment;

/// Resultado de un pago (HU-056, HU-058, D-18), primero y en grande.
///
/// Nunca confía en los parámetros de retorno de la URL (`?status=success`): consulta el
/// estado real al servidor cada 3 s hasta que el proveedor lo confirma. Si tarda más de un
/// minuto deja de esperar sin alarmar: el horario sigue apartado y se puede volver a
/// verificar.
class PaymentResultPage extends StatefulWidget {
  const PaymentResultPage({
    super.key,
    this.paymentId,
    this.appointmentId,
    this.patientId,
    this.pollInterval = const Duration(seconds: 3),
  });

  final String? paymentId;
  final String? appointmentId;
  final String? patientId;
  final Duration pollInterval;

  @override
  State<PaymentResultPage> createState() => _PaymentResultPageState();
}

class _PaymentResultPageState extends State<PaymentResultPage> {
  static const _maxPolls = 20;

  final _repo = serviceLocator<PaymentsRepository>();
  Timer? _timer;
  int _attempts = 0;
  PaymentView? _payment;
  Appointment? _appointment;
  bool _failedToCheck = false;
  bool _checking = true;

  bool get _hasReference =>
      (widget.paymentId ?? '').isNotEmpty || (widget.appointmentId ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hasReference) {
      _check();
      _loadAppointment();
    } else {
      _checking = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// La cita, para el resumen. Si no aparece, la pantalla funciona sin ella.
  Future<void> _loadAppointment() async {
    final id = widget.appointmentId;
    if (id == null || id.isEmpty) return;
    final r = await serviceLocator<SchedulingRepository>().subjectAppointments(
      patientId: widget.patientId,
    );
    if (!mounted) return;
    if (r case Success(value: final page)) {
      setState(
        () => _appointment = page.appointments.where((a) => a.appointmentId == id).firstOrNull,
      );
    }
  }

  Future<void> _check({bool restart = false}) async {
    _timer?.cancel();
    if (restart) _attempts = 0;
    setState(() => _checking = true);

    PaymentView? found;
    var failed = false;
    final paymentId = widget.paymentId;
    if (paymentId != null && paymentId.isNotEmpty) {
      switch (await _repo.myPaymentDetail(paymentId)) {
        case Success(value: final detail):
          found = detail.payment;
        case FailureResult():
          failed = true;
      }
    } else {
      switch (await _repo.subjectAppointmentPayments(
        widget.appointmentId!,
        patientId: widget.patientId,
      )) {
        case Success(value: final list):
          found = list.firstOrNull;
        case FailureResult():
          failed = true;
      }
    }
    if (!mounted) return;
    _attempts++;
    setState(() {
      _checking = false;
      if (found != null) _payment = found;
      _failedToCheck = failed && _payment == null;
    });
    final p = _payment;
    if (_attempts < _maxPolls && (p == null || p.isPending) && !failed) {
      _timer = Timer(widget.pollInterval, _check);
    }
  }

  void _toAppointments() => context.go('/citas');

  void _toAppointment() {
    final a = _appointment;
    if (a == null) return _toAppointments();
    context.go(
      subjectAppointmentPath(a.appointmentId, patientId: widget.patientId),
      extra: SubjectAppointmentArgs(appointment: a, patientId: widget.patientId),
    );
  }

  /// La tarjeta de la cita. Su estado sólo si ya refleja el pago: justo al confirmarse
  /// la cita puede seguir un momento como «Falta pagar».
  List<Widget> _summary({bool showStatus = false}) => [
    if (_appointment case final a?)
      AppointmentSummaryCard(
        appointment: a,
        showStatus: showStatus && a.status != 'PENDING_PAYMENT',
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final p = _payment;
    final toAppointments = UiButton(
      label: 'Ir a mis citas',
      variant: UiButtonVariant.secondary,
      expand: true,
      onPressed: _toAppointments,
    );

    if (!_hasReference) {
      return UiResultView(
        icon: Icons.receipt_long_outlined,
        tone: UiTone.neutral,
        title: 'No encontramos el pago',
        message: 'El enlace no trae a qué cita corresponde. Revisa tus citas o tus pagos.',
        actions: [
          toAppointments,
          UiButton(
            label: 'Ver mis pagos',
            variant: UiButtonVariant.text,
            expand: true,
            onPressed: () => context.go('/mis-pagos'),
          ),
        ],
      );
    }

    if (_failedToCheck) {
      return UiResultView(
        icon: Icons.wifi_off_rounded,
        tone: UiTone.warning,
        title: 'No pudimos revisar tu pago',
        message: 'Revisa tu conexión e intenta de nuevo. Si ya pagaste, tu horario sigue apartado.',
        details: _summary(),
        actions: [
          UiButton(
            label: 'Volver a verificar',
            icon: Icons.refresh_rounded,
            expand: true,
            loading: _checking,
            onPressed: () => _check(restart: true),
          ),
          toAppointments,
        ],
      );
    }

    switch (p?.status) {
      case 'SUCCEEDED':
        final paidAt = p!.confirmedAt ?? p.updatedAt;
        return UiResultView(
          icon: Icons.check_circle_outline_rounded,
          tone: UiTone.success,
          title: 'Pago confirmado',
          lead: Text(p.formattedAmount, style: ui.text.figure.copyWith(fontSize: 22)),
          message: 'Tu cita quedó confirmada.',
          details: [
            ..._summary(showStatus: true),
            if (paidAt != null)
              Text(
                'Pagado el ${dayMonth(paidAt)}, ${_hhmm(paidAt)}',
                textAlign: TextAlign.center,
                style: ui.text.meta,
              ),
          ],
          actions: [
            UiButton(label: 'Ver mi cita', expand: true, onPressed: _toAppointment),
            UiButton(
              label: 'Ver mis pagos',
              variant: UiButtonVariant.text,
              expand: true,
              onPressed: () => context.go('/mis-pagos'),
            ),
          ],
        );
      case 'FAILED' || 'CANCELLED':
        return UiResultView(
          icon: Icons.cancel_outlined,
          tone: UiTone.error,
          title: 'El pago no se completó',
          message:
              'El banco no aprobó el cobro o se canceló antes de terminar. Tu horario sigue '
              'apartado.',
          details: _summary(),
          actions: [
            if (_appointment case final a? when a.status == 'PENDING_PAYMENT')
              UiButton(
                label: 'Intentar de nuevo',
                icon: Icons.credit_card_rounded,
                expand: true,
                onPressed: () => startAppointmentPayment(context, a, patientId: widget.patientId),
              ),
            toAppointments,
          ],
        );
      case 'REFUNDED':
        return UiResultView(
          icon: Icons.replay_rounded,
          tone: UiTone.neutral,
          title: 'Pago reembolsado',
          lead: Text(p!.formattedAmount, style: ui.text.figure.copyWith(fontSize: 22)),
          message: 'La clínica te devolvió este pago.',
          details: _summary(),
          actions: [
            UiButton(
              label: 'Ver mis pagos',
              expand: true,
              onPressed: () => context.go('/mis-pagos'),
            ),
            toAppointments,
          ],
        );
    }

    // Pendiente (o todavía sin registro): se espera hasta un minuto.
    if (_attempts < _maxPolls) {
      return UiResultView(
        icon: Icons.hourglass_top_rounded,
        tone: UiTone.info,
        title: 'Confirmando tu pago',
        message: 'Esperamos la confirmación del banco. Suele tardar unos segundos.',
        details: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text('Verificando…', style: ui.text.support),
            ],
          ),
          ..._summary(),
        ],
        actions: [toAppointments],
      );
    }
    return UiResultView(
      icon: Icons.hourglass_bottom_rounded,
      tone: UiTone.warning,
      title: 'Tu pago sigue en proceso',
      message:
          'A veces el banco tarda unos minutos. Vuelve a verificar en un momento o revisa '
          'tus pagos más tarde; tu horario sigue apartado.',
      details: _summary(),
      actions: [
        UiButton(
          label: 'Volver a verificar',
          icon: Icons.refresh_rounded,
          variant: UiButtonVariant.secondary,
          expand: true,
          loading: _checking,
          onPressed: () => _check(restart: true),
        ),
        UiButton(
          label: 'Ir a mis citas',
          variant: UiButtonVariant.text,
          expand: true,
          onPressed: _toAppointments,
        ),
      ],
    );
  }
}

String _hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
