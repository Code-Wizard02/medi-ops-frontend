import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show whenInSentence;
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../scheduling/presentation/components/appointment_widgets.dart'
    show AppointmentDateBlock, SubjectAppointmentArgs, dayMonth, subjectAppointmentPath;
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';

/// La cita de un pago y, si no es tuya, de quién es.
class PaymentAppointment {
  const PaymentAppointment(this.appointment, {this.patientId, this.patientName});

  final Appointment appointment;

  /// Del representado; null si la cita es tuya.
  final String? patientId;
  final String? patientName;
}

/// Las citas tuyas y de tus representados, por id, para decir de qué es cada pago.
///
/// El pago sólo trae el id de la cita (pendientes-backend §8); se cruza con lo que ya
/// devuelven las citas. Lo que no aparezca se muestra como «Pago de cita».
Future<Map<String, PaymentAppointment>> loadPaymentAppointments() async {
  final repo = serviceLocator<SchedulingRepository>();
  final (upcoming, past, groups) = await (
    repo.subjectAppointments(),
    repo.subjectAppointments(past: true),
    repo.guardianAgenda(),
  ).wait;
  final out = <String, PaymentAppointment>{};
  for (final page in [upcoming, past]) {
    if (page case Success(value: final p)) {
      for (final a in p.appointments) {
        out[a.appointmentId] = PaymentAppointment(a);
      }
    }
  }
  if (groups case Success(value: final list)) {
    final pasts = await Future.wait([
      for (final g in list) repo.subjectAppointments(patientId: g.patientId, past: true),
    ]);
    for (final (i, g) in list.indexed) {
      final all = [...g.appointments, if (pasts[i] case Success(value: final p)) ...p.appointments];
      for (final a in all) {
        out[a.appointmentId] = PaymentAppointment(
          a,
          patientId: g.patientId,
          patientName: g.patientName,
        );
      }
    }
  }
  return out;
}

/// El estado de un pago en palabras del paciente.
(String, UiTone) patientPaymentStatus(PaymentView p) => switch (p.status) {
  'SUCCEEDED' => ('Pagado', UiTone.success),
  'REFUNDED' => ('Reembolsado', UiTone.neutral),
  'FAILED' => ('No se completó', UiTone.error),
  'CANCELLED' => ('Cancelado', UiTone.neutral),
  _ => ('Pendiente', UiTone.warning),
};

/// «$650.00»: en pesos no hace falta la moneda.
String shortMoney(int minor, String currency) {
  final s = formatMoneyMinor(minor, currency);
  return s.endsWith(' MXN') ? s.substring(0, s.length - 4) : s;
}

String _clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// «Consulta presencial · QA Medico1 · para Mateo», o «Pago de cita» si no se sabe.
String paymentConcept(PaymentAppointment? pa) {
  if (pa == null) return 'Pago de cita';
  final a = pa.appointment;
  return [
    a.serviceName.isNotEmpty ? a.serviceName : 'Cita',
    a.doctorLabel,
    if (pa.patientName != null && pa.patientName!.isNotEmpty)
      'para ${pa.patientName!.split(' ').first}',
  ].join(' · ');
}

/// Un pago en la lista: monto, de qué fue, cuándo y su estado.
class PaymentRow extends StatelessWidget {
  const PaymentRow({
    super.key,
    required this.payment,
    required this.onTap,
    this.appointment,
    this.selected = false,
  });

  final PaymentView payment;
  final PaymentAppointment? appointment;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final p = payment;
    final (label, tone) = patientPaymentStatus(p);
    final at = p.createdAt;
    final meta = [
      if (at != null) '${dayMonth(at)}, ${_clock(at)}',
      if (p.refundedAmountMinor > 0 && p.status != 'REFUNDED')
        'Te devolvieron ${shortMoney(p.refundedAmountMinor, p.currency)}',
    ].join(' · ');
    return Semantics(
      selected: selected,
      child: UiPressable(
        onTap: onTap,
        scale: 0.99,
        focusRadius: BorderRadius.zero,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: selected ? c.surfaceAlt : null,
            border: selected ? Border(left: BorderSide(color: c.primary, width: 3)) : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiIconBox(
                icon: Icons.credit_card_rounded,
                tone: tone == UiTone.error
                    ? UiTone.error
                    : tone == UiTone.success
                    ? UiTone.brand
                    : UiTone.neutral,
                size: 40,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            shortMoney(p.amountMinor, p.currency),
                            style: ui.text.figure.copyWith(fontSize: 17),
                          ),
                        ),
                        const SizedBox(width: 8),
                        UiStatusChip(label, tone: tone, dot: true),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(paymentConcept(appointment), style: ui.text.support),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(meta, style: ui.text.meta),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lo que pasó con un pago, sin jerga: un renglón por paso, sin repetirse.
List<(String, DateTime?)> plainPaymentEvents(List<PaymentEventView> events) {
  final out = <(String, DateTime?)>[];
  for (final e in events) {
    final label = switch (e.type) {
      'PAYMENT_CREATED' || 'CHECKOUT_CREATED' => 'Iniciaste el pago',
      'PAYMENT_PENDING' => 'El pago quedó en proceso',
      'PAYMENT_SUCCEEDED' => 'El banco aprobó el cobro',
      'PAYMENT_FAILED' => 'El pago no se completó',
      'PAYMENT_CANCELLED' => 'El pago se canceló',
      'REFUND_REQUESTED' => 'La clínica pidió el reembolso',
      'REFUND_SUCCEEDED' || 'PAYMENT_REFUNDED' => 'Te devolvieron el dinero',
      'REFUND_FAILED' => 'El reembolso no se completó',
      'APPOINTMENT_CONFIRMED' => 'Tu cita quedó confirmada',
      _ => null,
    };
    if (label == null || out.any((x) => x.$1 == label)) continue;
    out.add((label, e.occurredAt));
  }
  return out;
}

/// El recibo de un pago: monto, estado, la cita, qué pasó y los reembolsos.
class PaymentReceipt extends StatefulWidget {
  const PaymentReceipt({super.key, required this.payment, this.appointment, this.now});

  final PaymentView payment;
  final PaymentAppointment? appointment;
  final DateTime? now;

  @override
  State<PaymentReceipt> createState() => _PaymentReceiptState();
}

class _PaymentReceiptState extends State<PaymentReceipt> {
  AppResult<PaymentDetail>? _detail;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await serviceLocator<PaymentsRepository>().myPaymentDetail(
      widget.payment.paymentId,
    );
    if (mounted) setState(() => _detail = result);
  }

  String _summary(PaymentView p, DateTime now) {
    final refunded = p.refundedAmountMinor > 0 && p.status == 'SUCCEEDED'
        ? ' Te devolvieron ${shortMoney(p.refundedAmountMinor, p.currency)}.'
        : '';
    return switch (p.status) {
      'SUCCEEDED' => 'Pagaste ${whenInSentence(p.confirmedAt ?? p.updatedAt, now)}.$refunded',
      'REFUNDED' => 'Te devolvieron el pago completo.',
      'FAILED' => 'El pago no se completó.',
      'CANCELLED' => 'El pago se canceló.',
      _ => 'El pago sigue en proceso.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final now = widget.now ?? DateTime.now();
    final detail = switch (_detail) {
      Success(value: final d) => d,
      _ => null,
    };
    final p = detail?.payment ?? widget.payment;
    final (label, tone) = patientPaymentStatus(p);
    final pa = widget.appointment;
    Widget section(String title, Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: ui.text.section),
        const SizedBox(height: 10),
        child,
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              formatMoneyMinor(p.amountMinor, p.currency),
              style: ui.text.figure.copyWith(fontSize: 30),
            ),
            UiStatusChip(label, tone: tone, dot: true),
          ],
        ),
        const SizedBox(height: 4),
        Text(_summary(p, now), style: ui.text.support),
        if (pa != null) ...[const SizedBox(height: 24), section('Cita', _AppointmentCard(pa: pa))],
        const SizedBox(height: 24),
        switch (_detail) {
          null => const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
          FailureResult(failure: final f) => UiNotice(
            tone: UiTone.error,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar el detalle',
            body: f.message,
            action: UiButton(
              label: 'Reintentar',
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              onPressed: () {
                setState(() => _detail = null);
                _load();
              },
            ),
          ),
          Success(value: final d) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              section('Qué pasó', _Timeline(steps: plainPaymentEvents(d.events), now: now)),
              const SizedBox(height: 24),
              section(
                'Reembolsos',
                d.refunds.isEmpty
                    ? Text('Sin reembolsos.', style: ui.text.support)
                    : UiItemList(
                        children: [
                          for (final r in d.refunds)
                            UiListItem(
                              title: shortMoney(r.amountMinor, r.currency),
                              detail: switch (r.status) {
                                'SUCCEEDED' =>
                                  'Te lo devolvieron ${whenInSentence(r.updatedAt ?? r.createdAt, now)}',
                                'FAILED' || 'CANCELLED' => 'No se completó',
                                _ => 'En proceso desde ${whenInSentence(r.createdAt, now)}',
                              },
                              meta: r.status == 'SUCCEEDED'
                                  ? 'Puede tardar unos días en verse en tu estado de cuenta.'
                                  : null,
                              trailing: switch (r.status) {
                                'SUCCEEDED' => const UiStatusChip('Devuelto', tone: UiTone.success),
                                'FAILED' || 'CANCELLED' => const UiStatusChip(
                                  'No se completó',
                                  tone: UiTone.error,
                                ),
                                _ => const UiStatusChip('En proceso', tone: UiTone.warning),
                              },
                            ),
                        ],
                      ),
              ),
            ],
          ),
        },
        const SizedBox(height: 20),
        Text('Referencia para soporte: ${p.paymentId}', style: ui.text.meta),
      ],
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({required this.pa});

  final PaymentAppointment pa;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final a = pa.appointment;
    final org = a.organizationName ?? '';
    return UiCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      onTap: () => context.push(
        subjectAppointmentPath(a.appointmentId, patientId: pa.patientId),
        extra: SubjectAppointmentArgs(
          appointment: a,
          patientId: pa.patientId,
          patientName: pa.patientName,
        ),
      ),
      semanticLabel: 'Ver la cita',
      child: Row(
        children: [
          AppointmentDateBlock(date: a.date),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${a.time} · ${a.serviceName}', style: ui.text.item),
                const SizedBox(height: 2),
                Text(a.doctorLabel, style: ui.text.support),
                if (org.isNotEmpty) Text(org, style: ui.text.meta),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: ui.colors.textTertiary),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps, required this.now});

  final List<(String, DateTime?)> steps;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    if (steps.isEmpty) {
      return Text('Aún no hay movimientos.', style: ui.text.support);
    }
    return UiCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (final (i, (title, at)) in steps.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 10,
                    child: Column(
                      children: [
                        const SizedBox(height: 5),
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                        ),
                        if (i < steps.length - 1)
                          Expanded(
                            child: Container(
                              width: 2,
                              margin: const EdgeInsets.only(top: 4),
                              color: uiSubtleBorder(c),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: i < steps.length - 1 ? 14 : 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: ui.text.item.copyWith(fontSize: 14)),
                          if (at != null)
                            Text('${dayMonth(at)}, ${_clock(at)}', style: ui.text.meta),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
