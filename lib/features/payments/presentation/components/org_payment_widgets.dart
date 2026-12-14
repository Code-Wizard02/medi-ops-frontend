import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show whenInSentence;
import '../../../scheduling/domain/scheduling_models.dart'
    show Appointment, appointmentStatusLabels;
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../scheduling/presentation/components/appointment_widgets.dart'
    show AppointmentDateBlock, dayMonth;
import '../../../scheduling/presentation/pages/agenda_page.dart' show AppointmentRouteArgs;
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import 'patient_payment_widgets.dart' show shortMoney;

// ─────────────────────────── la cita de cada pago ───────────────────────────

final _appointmentCache = <String, Appointment?>{};

/// Las citas de los pagos, por id. El pago sólo trae el id de la cita y del paciente
/// (pendientes-backend §8): el paciente, el servicio y el médico salen de la cita. Lo que
/// no se encuentre queda fuera y el pago se muestra como «Pago de cita».
Future<Map<String, Appointment>> loadOrgPaymentAppointments(
  String org,
  Iterable<String> appointmentIds,
) async {
  final repo = serviceLocator<SchedulingRepository>();
  final missing = {
    for (final id in appointmentIds)
      if (id.isNotEmpty && !_appointmentCache.containsKey('$org/$id')) id,
  };
  await Future.wait([
    for (final id in missing)
      repo.appointment(org, id).then((r) {
        _appointmentCache['$org/$id'] = switch (r) {
          Success(value: final a) => a,
          _ => null,
        };
      }),
  ]);
  return {for (final id in appointmentIds) id: ?_appointmentCache['$org/$id']};
}

/// Para las pruebas.
@visibleForTesting
void clearOrgPaymentAppointments() => _appointmentCache.clear();

// ─────────────────────────── etiquetas ───────────────────────────

String _clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// El estado de un pago para la clínica.
(String, UiTone) orgPaymentStatus(PaymentView p) => switch (p.status) {
  'SUCCEEDED' => ('Confirmado', UiTone.success),
  'REFUNDED' => ('Reembolsado', UiTone.neutral),
  'FAILED' => ('Fallido', UiTone.error),
  'CANCELLED' => ('Cancelado', UiTone.neutral),
  _ => ('Pendiente', UiTone.warning),
};

/// Lo que se añade junto a la hora: «Esperando el pago», «Se devolvieron $150.00».
String? orgPaymentNote(PaymentView p) {
  if (p.isPending) return 'Esperando el pago';
  if (p.status == 'REFUNDED') return 'Se devolvieron ${shortMoney(p.amountMinor, p.currency)}';
  if (p.refundedAmountMinor > 0) {
    return 'Se devolvieron ${shortMoney(p.refundedAmountMinor, p.currency)}';
  }
  return null;
}

/// «Consulta presencial · QA Medico1», o «Pago de cita» si no se encontró la cita.
String orgPaymentConcept(Appointment? a) {
  if (a == null) return 'Pago de cita';
  return [a.serviceName.isNotEmpty ? a.serviceName : 'Cita', a.doctorLabel].join(' · ');
}

String orgPaymentPayer(Appointment? a) =>
    a != null && a.patientName.isNotEmpty ? a.patientName : 'Paciente';

/// Lo que pasó con un pago, para el equipo, sin repetir pasos.
List<(String, DateTime?, String?)> staffPaymentEvents(List<PaymentEventView> events) {
  final out = <(String, DateTime?, String?)>[];
  for (final e in events) {
    final who = e.actorLabel.isEmpty || e.actorLabel.toLowerCase() == 'sistema'
        ? null
        : e.actorLabel;
    final label = switch (e.type) {
      'PAYMENT_CREATED' || 'CHECKOUT_CREATED' => 'Se inició el pago',
      'PAYMENT_PENDING' => 'El pago quedó en proceso',
      'PAYMENT_SUCCEEDED' => 'Stripe confirmó el cobro',
      'PAYMENT_FAILED' => 'El pago no se completó',
      'PAYMENT_CANCELLED' => 'El pago se canceló',
      'REFUND_REQUESTED' => 'Se pidió un reembolso',
      'REFUND_SUCCEEDED' || 'PAYMENT_REFUNDED' => 'Stripe confirmó el reembolso',
      'REFUND_FAILED' => 'El reembolso no se completó',
      'MANUAL_RECONCILIATION' => 'Se concilió a mano',
      'APPOINTMENT_CONFIRMED' => 'La cita quedó confirmada',
      'RECONCILIATION_FLAGGED' => 'Se marcó para revisar',
      _ => null,
    };
    if (label == null || out.any((x) => x.$1 == label)) continue;
    out.add((label, e.occurredAt, who));
  }
  return out;
}

// ─────────────────────────── fila ───────────────────────────

/// Un pago en la lista de la clínica: paciente, monto, servicio, médico y estado.
class OrgPaymentRow extends StatelessWidget {
  const OrgPaymentRow({
    super.key,
    required this.payment,
    required this.onTap,
    this.appointment,
    this.selected = false,
    this.footer = const [],
    this.note,
  });

  final PaymentView payment;
  final Appointment? appointment;
  final VoidCallback onTap;
  final bool selected;
  final List<Widget> footer;

  /// Reemplaza la nota de la fila («Stripe no ha avisado si se cobró»).
  final String? note;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final p = payment;
    final (label, tone) = orgPaymentStatus(p);
    final at = p.createdAt;
    final meta = [if (at != null) _clock(at), ?(note ?? orgPaymentNote(p))].join(' · ');
    return Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? c.surfaceAlt : null,
          border: selected ? Border(left: BorderSide(color: c.primary, width: 3)) : null,
        ),
        child: UiListItem(
          title: orgPaymentPayer(appointment),
          leading: UiAvatar(name: orgPaymentPayer(appointment), tone: UiTone.neutral),
          trailing: Text(
            shortMoney(p.amountMinor, p.currency),
            style: ui.text.item.copyWith(fontSize: 15.5),
          ),
          detail: orgPaymentConcept(appointment),
          body: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                UiStatusChip(label, tone: tone, dot: true),
                if (meta.isNotEmpty) Text(meta, style: ui.text.meta),
              ],
            ),
          ),
          footer: footer,
          chevron: footer.isEmpty,
          onTap: onTap,
        ),
      ),
    );
  }
}

// ─────────────────────────── detalle ───────────────────────────

/// El detalle de un pago para la clínica: monto y estado, la cita, los reembolsos (con
/// «Reembolsar» si se puede), qué pasó y la referencia. [onChanged] avisa si se pidió un
/// reembolso para recargar la lista.
class OrgPaymentDetail extends StatefulWidget {
  const OrgPaymentDetail({
    super.key,
    required this.organizationId,
    required this.payment,
    this.appointment,
    this.canRefund = false,
    this.onChanged,
    this.now,
  });

  final String organizationId;
  final PaymentView payment;
  final Appointment? appointment;
  final bool canRefund;
  final VoidCallback? onChanged;
  final DateTime? now;

  @override
  State<OrgPaymentDetail> createState() => _OrgPaymentDetailState();
}

class _OrgPaymentDetailState extends State<OrgPaymentDetail> {
  final _repo = serviceLocator<PaymentsRepository>();
  AppResult<PaymentDetail>? _detail;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant OrgPaymentDetail old) {
    super.didUpdateWidget(old);
    if (old.payment.paymentId != widget.payment.paymentId) {
      setState(() => _detail = null);
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.payment.paymentId;
    final result = await _repo.orgPaymentDetail(widget.organizationId, id);
    if (mounted && widget.payment.paymentId == id) setState(() => _detail = result);
  }

  Future<void> _refund(PaymentView p) async {
    final payer = orgPaymentPayer(widget.appointment);
    final input = await showUiSheet<RefundRequest>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => RefundSheet(
        payment: p,
        payerName: payer,
        send: (r) => _repo.createRefund(
          widget.organizationId,
          p.paymentId,
          amountMinor: r.amountMinor,
          reason: r.reason,
          idempotencyKey: r.idempotencyKey,
        ),
      ),
    );
    if (input == null || !mounted) return;
    final amount = shortMoney(input.amountMinor ?? p.refundableMinor, p.currency);
    showUiToast(
      context,
      'Pediste el reembolso de $amount',
      subtitle: 'Stripe avisa cuando quede; el estado se actualiza solo.',
    );
    widget.onChanged?.call();
    setState(() => _detail = null);
    await _load();
  }

  String _summary(PaymentView p, DateTime now) {
    final who = orgPaymentPayer(widget.appointment);
    return switch (p.status) {
      'SUCCEEDED' => '$who pagó con tarjeta ${whenInSentence(p.confirmedAt ?? p.updatedAt, now)}.',
      'REFUNDED' => 'Se devolvió el pago completo.',
      'FAILED' => 'El pago no se completó; no se cobró nada.',
      'CANCELLED' => 'El pago se canceló; no se cobró nada.',
      _ => 'Esperando que $who termine de pagar.',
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
    final pendingRefund = detail?.refunds.any((r) => r.status == 'PENDING') ?? false;
    final (label, tone) = pendingRefund
        ? ('Reembolso en proceso', UiTone.warning)
        : orgPaymentStatus(p);
    final a = widget.appointment;
    Widget section(String title, Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: ui.text.section),
        const SizedBox(height: 10),
        child,
      ],
    );
    final canRefund = widget.canRefund && p.canRefund && !pendingRefund;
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
        if (a != null) ...[
          const SizedBox(height: 24),
          section('Cita', _AppointmentCard(appointment: a)),
        ],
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
              section(
                'Reembolsos',
                d.refunds.isEmpty
                    ? UiCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              canRefund
                                  ? 'Sin reembolsos. Puedes devolver todo el pago o una parte.'
                                  : 'Sin reembolsos.',
                              style: ui.text.body,
                            ),
                            if (canRefund) ...[
                              const SizedBox(height: 12),
                              UiButton(
                                label: 'Reembolsar',
                                icon: Icons.undo_rounded,
                                variant: UiButtonVariant.secondary,
                                size: UiButtonSize.sm,
                                onPressed: () => _refund(p),
                              ),
                            ],
                          ],
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          UiItemList(
                            children: [
                              for (final r in d.refunds)
                                UiListItem(
                                  leading: UiIconBox(
                                    icon: Icons.undo_rounded,
                                    tone: switch (r.status) {
                                      'SUCCEEDED' => UiTone.success,
                                      'FAILED' || 'CANCELLED' => UiTone.error,
                                      _ => UiTone.warning,
                                    },
                                    size: 36,
                                  ),
                                  title: r.amountMinor >= p.amountMinor
                                      ? '${shortMoney(r.amountMinor, r.currency)} · todo el pago'
                                      : shortMoney(r.amountMinor, r.currency),
                                  detail: r.reason.isEmpty ? null : '«${r.reason}»',
                                  meta: [
                                    if (r.createdAt != null)
                                      'Pedido ${whenInSentence(r.createdAt, now)}',
                                    if ((r.requestedByName ?? '').isNotEmpty)
                                      'por ${r.requestedByName}',
                                  ].join(' '),
                                  trailing: switch (r.status) {
                                    'SUCCEEDED' => const UiStatusChip(
                                      'Devuelto',
                                      tone: UiTone.success,
                                    ),
                                    'FAILED' || 'CANCELLED' => const UiStatusChip(
                                      'No se completó',
                                      tone: UiTone.error,
                                    ),
                                    _ => const UiStatusChip(
                                      'En proceso',
                                      tone: UiTone.warning,
                                      dot: true,
                                    ),
                                  },
                                ),
                            ],
                          ),
                          if (canRefund) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: UiButton(
                                label: 'Reembolsar otra parte',
                                icon: Icons.undo_rounded,
                                variant: UiButtonVariant.secondary,
                                size: UiButtonSize.sm,
                                onPressed: () => _refund(p),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 24),
              section('Qué pasó', _Timeline(steps: staffPaymentEvents(d.events))),
            ],
          ),
        },
        const SizedBox(height: 20),
        Row(
          children: [
            Flexible(
              child: Text(
                'Referencia ${p.paymentId} · ${p.provider.isEmpty ? 'Stripe' : _provider(p.provider)}',
                style: ui.text.meta,
              ),
            ),
            UiPressable(
              onTap: () {
                Clipboard.setData(ClipboardData(text: p.paymentId));
                showUiToast(context, 'Copiaste la referencia', icon: Icons.content_copy_rounded);
              },
              semanticLabel: 'Copiar la referencia',
              scale: 0.9,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.content_copy_rounded, size: 15, color: ui.colors.textTertiary),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _provider(String p) => switch (p.toLowerCase()) {
  'stripe' => 'Stripe',
  'mock' => 'Prueba',
  final o => o[0].toUpperCase() + o.substring(1).toLowerCase(),
};

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({required this.appointment});

  final Appointment appointment;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final a = appointment;
    final status = appointmentStatusLabels[a.status]?.$1;
    return UiCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      onTap: () => context.push(
        '/agenda/cita/${a.appointmentId}',
        extra: AppointmentRouteArgs(appointment: a, backLabel: 'Pago'),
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
                Text(orgPaymentPayer(a), style: ui.text.support),
                Text(['Con ${a.doctorLabel}', ?status].join(' · '), style: ui.text.meta),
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
  const _Timeline({required this.steps});

  final List<(String, DateTime?, String?)> steps;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    if (steps.isEmpty) return Text('Aún no hay movimientos.', style: ui.text.support);
    return UiCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (final (i, (title, at, who)) in steps.indexed)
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
                          Text(
                            [
                              if (at != null) '${dayMonth(at)}, ${_clock(at)}',
                              if (who != null) 'por $who',
                            ].join(' · '),
                            style: ui.text.meta,
                          ),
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

// ─────────────────────────── reembolso y conciliación ───────────────────────────

/// Lo que se pidió en la hoja de reembolso.
class RefundRequest {
  const RefundRequest({this.amountMinor, required this.reason, required this.idempotencyKey});

  /// Null: todo lo que queda por devolver.
  final int? amountMinor;
  final String reason;
  final String idempotencyKey;
}

/// Reembolsar todo o una parte, con motivo (5 a 500 letras, HU-059). Envía la solicitud y
/// devuelve lo pedido cuando el servidor la acepta.
class RefundSheet extends StatefulWidget {
  const RefundSheet({
    super.key,
    required this.payment,
    required this.payerName,
    required this.send,
  });

  final PaymentView payment;
  final String payerName;
  final Future<AppResult<RefundResult>> Function(RefundRequest) send;

  @override
  State<RefundSheet> createState() => _RefundSheetState();
}

class _RefundSheetState extends State<RefundSheet> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _key = IdempotencyKey.generate();
  bool _partial = false;
  bool _tried = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  int? get _partialMinor => parseMajorToMinor(_amount.text);

  String? get _amountError {
    if (!_partial) return null;
    final v = _partialMinor;
    if (v == null || v <= 0) return _tried ? 'Escribe el monto, por ejemplo 150.00.' : null;
    if (v > widget.payment.refundableMinor) {
      return 'Puedes devolver hasta ${shortMoney(widget.payment.refundableMinor, widget.payment.currency)}.';
    }
    return null;
  }

  String? get _reasonError {
    final r = _reason.text.trim();
    if (r.length > 500) return 'Máximo 500 letras.';
    if (!_tried) return null;
    if (r.isEmpty) return 'Escribe el motivo del reembolso.';
    if (r.length < 5) return 'Escribe al menos 5 letras.';
    return null;
  }

  Future<void> _submit() async {
    setState(() => _tried = true);
    if (_amountError != null || _reasonError != null) return;
    final request = RefundRequest(
      amountMinor: _partial ? _partialMinor : null,
      reason: _reason.text.trim(),
      idempotencyKey: _key,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.send(request);
    if (!mounted) return;
    switch (result) {
      case Success():
        Navigator.of(context).pop(request);
      case FailureResult(failure: final f):
        setState(() {
          _busy = false;
          _error = f.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final p = widget.payment;
    final max = shortMoney(p.refundableMinor, p.currency);
    final amount = !_partial
        ? max
        : (_partialMinor == null || _amountError != null
              ? null
              : shortMoney(_partialMinor!, p.currency));
    final reasonEmpty = _reason.text.trim().length < 5;
    final created = p.createdAt;
    return UiSheet(
      title: 'Reembolsar a ${widget.payerName.split(' ').take(2).join(' ')}',
      subtitle: [
        if (created != null) 'Pago del ${dayMonth(created)}',
        formatMoneyMinor(p.amountMinor, p.currency),
      ].join(' · '),
      actionFlex: const [1, 2],
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: amount == null ? 'Reembolsar' : 'Reembolsar $amount',
          variant: UiButtonVariant.danger,
          loading: _busy,
          reason: reasonEmpty ? 'Escribe el motivo' : null,
          onPressed: _busy || reasonEmpty ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cuánto', style: ui.text.item.copyWith(fontSize: 15)),
          const SizedBox(height: 4),
          UiRadioRow(
            title: p.refundedAmountMinor > 0 ? 'Todo lo que queda' : 'Todo el pago',
            help: formatMoneyMinor(p.refundableMinor, p.currency),
            selected: !_partial,
            onTap: () => setState(() => _partial = false),
          ),
          UiRadioRow(
            title: 'Una parte',
            help: 'Tú dices cuánto.',
            selected: _partial,
            onTap: () => setState(() => _partial = true),
            divider: true,
          ),
          if (_partial) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: UiField(
                label: 'Monto',
                controller: _amount,
                hint: '150.00',
                unit: p.currency.isEmpty ? 'MXN' : p.currency,
                help: 'Hasta $max.',
                error: _amountError,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
          const SizedBox(height: 18),
          UiField(
            label: 'Motivo',
            required: true,
            controller: _reason,
            lines: 2,
            hint: 'Ej. la paciente canceló a tiempo',
            help: 'Queda en el historial del pago.',
            error: _reasonError,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          const UiNotice(
            tone: UiTone.info,
            icon: Icons.info_outline_rounded,
            body:
                'El dinero vuelve a la tarjeta en 5 a 10 días hábiles. La cita no se '
                'cancela sola.',
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se pidió el reembolso',
              body: _error,
            ),
          ],
        ],
      ),
    );
  }
}

/// Conciliar a mano un pago que no cuadró (HU-060): motivo de 5 a 500 letras. Devuelve
/// el motivo.
class ReconcileSheet extends StatefulWidget {
  const ReconcileSheet({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  State<ReconcileSheet> createState() => _ReconcileSheetState();
}

class _ReconcileSheetState extends State<ReconcileSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final text = _reason.text.trim();
    final ok = text.length >= 5 && text.length <= 500;
    return UiSheet(
      title: widget.title,
      subtitle: widget.subtitle,
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Conciliar',
          icon: Icons.balance_rounded,
          reason: ok ? null : 'Escribe el motivo',
          onPressed: ok ? () => Navigator.of(context).pop(text) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Le preguntamos a Stripe cómo quedó el pago y, si ya se cobró, confirmamos la '
            'cita. Nunca se le vuelve a cobrar al paciente.',
            style: ui.text.body,
          ),
          const SizedBox(height: 16),
          UiField(
            label: 'Motivo',
            required: true,
            controller: _reason,
            lines: 2,
            hint: 'Ej. la paciente dice que ya pagó',
            help: 'Entre 5 y 500 letras. Queda en el historial del pago.',
            error: text.length > 500 ? 'Máximo 500 letras.' : null,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}
