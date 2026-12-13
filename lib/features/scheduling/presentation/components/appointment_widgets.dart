import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../notifications/presentation/components/appointment_notifications_timeline.dart';
import '../../../payments/presentation/components/payment_widgets.dart'
    show startAppointmentPayment;
import '../../../telemedicine/infrastructure/telemedicine_repository.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show isJoinableVideo, joinVideoRoom;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';

// ═════════════════════════ fechas y montos ═════════════════════════
const _weekdaysCaps = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
const _weekdaysShort = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _weekdaysLong = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
const _monthsShort = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];
const _monthsLong = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// «Sábado 28 de noviembre» a partir de AAAA-MM-DD.
String longDay(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${_weekdaysLong[d.weekday - 1]} ${d.day} de ${_monthsLong[d.month - 1]}';
}

/// «Sáb 28 nov».
String shortDay(DateTime d) =>
    '${_weekdaysShort[d.weekday - 1]} ${d.day} ${_monthsShort[d.month - 1]}';

/// «27 nov».
String dayMonth(DateTime d) => '${d.day} ${_monthsShort[d.month - 1]}';

/// «Lun», «Mar»… del día.
String weekdayShort(DateTime d) => _weekdaysShort[d.weekday - 1];

/// «Noviembre 2026» para agrupar el historial.
String monthTitle(DateTime d) {
  final m = _monthsLong[d.month - 1];
  return '${m[0].toUpperCase()}${m.substring(1)} ${d.year}';
}

/// «650.00» → «$650»; «650.50» → «$650.50». Null si no hay precio.
String? priceLabel(String? price) {
  if (price == null || price.trim().isEmpty) return null;
  final p = price.trim();
  return '\$${p.endsWith('.00') ? p.substring(0, p.length - 3) : p}';
}

/// «Pagar $650» o, si no se conoce el monto, «Pagar cita».
String payLabel(String? price) => price == null ? 'Pagar cita' : 'Pagar $price';

// ═════════════════════════ estados ═════════════════════════
/// Cómo se nombra el estado para quien se atiende (o su tutor): lo que le toca hacer.
UiStatusLabel subjectStatus(Appointment a, {bool forOther = false}) => switch (a.status) {
  'PENDING_PAYMENT' => ('Falta pagar', UiTone.warning),
  'SCHEDULED' => ('Por confirmar', UiTone.info),
  'CONFIRMED' => ('Confirmada', UiTone.success),
  'IN_ROOM' => ('En sala', UiTone.brand),
  'ATTENDED' => ('Atendida', UiTone.neutral),
  'CANCELLED' => ('Cancelada', UiTone.neutral),
  'NO_SHOW' => (forOther ? 'No asistió' : 'No asististe', UiTone.error),
  _ => appointmentStatusInfo[a.status] ?? (a.status, UiTone.neutral),
};

/// Ya pasó o se cerró: la fecha se pinta en gris.
bool isClosedAppointment(Appointment a) =>
    const {'ATTENDED', 'CANCELLED', 'NO_SHOW'}.contains(a.status);

/// Precio de cada servicio de las citas, para «Pagar $650». Una consulta por clínica
/// (y por representado); si falla, el botón dice «Pagar cita».
Future<Map<String, String>> loadServicePrices(Iterable<(Appointment, String?)> appointments) async {
  final repo = serviceLocator<SchedulingRepository>();
  final keys = {for (final (a, p) in appointments) (a.organizationId, p)};
  final catalogs = await Future.wait([
    for (final (org, p) in keys) repo.subjectCatalog(org, patientId: p),
  ]);
  final prices = <String, String>{};
  for (final r in catalogs) {
    if (r case Success(value: final c)) {
      for (final s in c.services) {
        final label = priceLabel(s.price);
        if (s.requiresPayment && label != null) {
          prices['${c.organizationId}|${s.serviceId}'] = label;
        }
      }
    }
  }
  return {
    for (final (a, _) in appointments)
      a.appointmentId: ?prices['${a.organizationId}|${a.serviceId}'],
  };
}

// ═════════════════════════ piezas ═════════════════════════
/// La fecha en bloque (día, número y mes), la misma del inicio.
class AppointmentDateBlock extends StatelessWidget {
  const AppointmentDateBlock({super.key, required this.date, this.size = 54, this.muted = false});

  /// AAAA-MM-DD.
  final String date;
  final double size;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final d = DateTime.tryParse(date);
    if (d == null) return SizedBox(width: size);
    final color = muted ? c.textSecondary : c.primary;
    final scale = size / 54;
    return Semantics(
      label: longDay(date),
      excludeSemantics: true,
      child: Container(
        width: size,
        padding: EdgeInsets.fromLTRB(0, 7 * scale, 0, 8 * scale),
        decoration: BoxDecoration(
          color: muted ? c.surfaceAlt : UiTone.brand.container(c),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              _weekdaysCaps[d.weekday - 1],
              style: ui.text.meta.copyWith(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
            Text(
              '${d.day}',
              style: ui.text.figure.copyWith(fontSize: 24 * scale, color: color, height: 1.05),
            ),
            Text(
              _monthsShort[d.month - 1],
              style: ui.text.meta.copyWith(fontSize: 11, color: color, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Estado de la cita y, si ya se pagó, «Pagada».
class AppointmentChips extends StatelessWidget {
  const AppointmentChips({super.key, required this.appointment, this.forOther = false});

  final Appointment appointment;
  final bool forOther;

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    final (label, tone) = subjectStatus(a, forOther: forOther);
    final paid = a.requiresPayment && const {'CONFIRMED', 'IN_ROOM', 'ATTENDED'}.contains(a.status);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        UiStatusChip(label, tone: tone, dot: true),
        if (paid) const UiStatusChip('Pagada', tone: UiTone.success, dot: true),
      ],
    );
  }
}

/// Una cita en la lista: fecha, hora y servicio, con quién y una sola acción, la que
/// toca (pagar o entrar a la sala). Lo demás está en el detalle.
class AppointmentRow extends StatelessWidget {
  const AppointmentRow({
    super.key,
    required this.appointment,
    required this.onTap,
    this.selected = false,
    this.showOrganization = false,
    this.forOther = false,
    this.action,
  });

  final Appointment appointment;
  final VoidCallback onTap;

  /// La que se ve en el panel de la derecha (ventana ancha).
  final bool selected;

  /// Sólo si te atienden en más de una clínica.
  final bool showOrganization;
  final bool forOther;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final a = appointment;
    final org = a.organizationName ?? '';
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppointmentDateBlock(date: a.date, muted: isClosedAppointment(a)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${a.time} · ${a.serviceName}', style: ui.text.item),
                        const SizedBox(height: 2),
                        Text(
                          [a.doctorLabel, if (showOrganization && org.isNotEmpty) org].join(' · '),
                          style: ui.text.support,
                        ),
                        const SizedBox(height: 6),
                        AppointmentChips(appointment: a, forOther: forOther),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
                  ),
                ],
              ),
              if (action != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12, left: 68),
                  child: Align(alignment: Alignment.centerLeft, child: action),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Resumen de una cita en una tarjeta (pantallas de resultado).
class AppointmentSummaryCard extends StatelessWidget {
  const AppointmentSummaryCard({super.key, required this.appointment, this.showStatus = false});

  final Appointment appointment;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final a = appointment;
    return UiCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                if (showStatus) ...[const SizedBox(height: 6), AppointmentChips(appointment: a)],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fecha grande, horario, servicio y estado: la cabecera del detalle.
class AppointmentHeading extends StatelessWidget {
  const AppointmentHeading({super.key, required this.appointment, this.forName});

  final Appointment appointment;

  /// Nombre del representado, si la cita no es tuya.
  final String? forName;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final a = appointment;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppointmentDateBlock(date: a.date, size: 60, muted: isClosedAppointment(a)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(longDay(a.date), style: ui.text.meta),
              const SizedBox(height: 2),
              Semantics(
                header: true,
                child: Text(
                  a.endTime.isEmpty ? a.time : '${a.time} a ${a.endTime}',
                  style: ui.text.screen.copyWith(fontSize: 24),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [a.serviceName, if (forName != null) 'para $forName'].join(' · '),
                style: ui.text.support,
              ),
              const SizedBox(height: 6),
              AppointmentChips(appointment: a, forOther: forName != null),
            ],
          ),
        ),
      ],
    );
  }
}

/// Pide el motivo para cancelar (la clínica lo ve). Null si se mantiene la cita.
Future<String?> askCancelReason(BuildContext context, Appointment a, {bool forOther = false}) {
  final reason = TextEditingController();
  return showUiDialog<String>(
    context: context,
    useRootNavigator: true,
    builder: (dctx) => StatefulBuilder(
      builder: (dctx, setState) {
        final text = reason.text.trim();
        return UiConfirmDialog(
          title: forOther ? '¿Cancelar la cita?' : '¿Cancelar tu cita?',
          body: '${longDay(a.date)} a las ${a.time} con ${a.doctorLabel}.',
          icon: Icons.close_rounded,
          danger: true,
          content: UiField(
            label: 'Motivo',
            controller: reason,
            hint: 'Ej. Ya me siento mejor',
            help: 'La clínica lo ve.',
            lines: 2,
            onChanged: (_) => setState(() {}),
          ),
          confirmLabel: 'Cancelar cita',
          keepLabel: 'Mantener cita',
          onConfirm: text.length < 3 ? null : () => Navigator.of(dctx).pop(text),
          onKeep: () => Navigator.of(dctx).pop(),
        );
      },
    ),
  );
}

/// Lo que se pasa al abrir una cita del paciente o de un representado.
class SubjectAppointmentArgs {
  const SubjectAppointmentArgs({
    required this.appointment,
    this.patientId,
    this.patientName,
    this.canManage = true,
    this.price,
  });

  final Appointment appointment;

  /// Del representado; null si es tuya.
  final String? patientId;
  final String? patientName;
  final bool canManage;

  /// «$650», si se conoce.
  final String? price;
}

/// Ruta del detalle de una cita del paciente o de un representado.
String subjectAppointmentPath(String appointmentId, {String? patientId}) => Uri(
  path: '/citas/cita/$appointmentId',
  queryParameters: patientId == null ? null : {'para': patientId},
).toString();

/// El detalle bajo la cabecera: qué falta (pagar), los datos, los avisos y, al final,
/// cambiar o cancelar. Lo usan la subpantalla del teléfono y el panel de la ventana ancha.
class SubjectAppointmentDetail extends StatefulWidget {
  const SubjectAppointmentDetail({
    super.key,
    required this.args,
    required this.onChanged,
    this.now,
  });

  final SubjectAppointmentArgs args;

  /// La cita cambió (se reprogramó o se canceló).
  final ValueChanged<Appointment> onChanged;
  final DateTime? now;

  @override
  State<SubjectAppointmentDetail> createState() => _SubjectAppointmentDetailState();
}

class _SubjectAppointmentDetailState extends State<SubjectAppointmentDetail> {
  bool _busy = false;
  String? _price;

  SubjectAppointmentArgs get _args => widget.args;
  Appointment get _a => _args.appointment;

  @override
  void initState() {
    super.initState();
    _loadPrice();
  }

  @override
  void didUpdateWidget(SubjectAppointmentDetail old) {
    super.didUpdateWidget(old);
    if (old.args.appointment.appointmentId != _a.appointmentId) _loadPrice();
  }

  Future<void> _loadPrice() async {
    _price = _args.price;
    if (_price != null || !_a.requiresPayment) return;
    final prices = await loadServicePrices([(_a, _args.patientId)]);
    if (mounted) setState(() => _price = prices[_a.appointmentId]);
  }

  Future<void> _cancel() async {
    final reason = await askCancelReason(context, _a, forOther: _args.patientId != null);
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    final result = await serviceLocator<SchedulingRepository>().cancelAsSubject(
      _a.appointmentId,
      reason,
      patientId: _args.patientId,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final updated):
        showUiToast(context, 'Cita cancelada', icon: Icons.event_busy_outlined);
        widget.onChanged(updated);
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No pudimos cancelar la cita',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  Future<void> _reschedule() async {
    final updated = await context.push<Appointment>(
      '/citas/cita/${_a.appointmentId}/cambiar',
      extra: _args,
    );
    if (updated != null && mounted) widget.onChanged(updated);
  }

  /// El servicio con su duración, sin repetir la modalidad si ya la dice el nombre.
  String _service() {
    final name = _a.serviceName.toLowerCase();
    final video = _a.modality == 'VIDEOCONSULTA';
    final says = video ? name.contains('video') : name.contains('presencial');
    return [
      _a.serviceName,
      if (!says) modalityLabels[_a.modality] ?? _a.modality,
      '${_a.durationMin} min',
    ].where((s) => s.isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final a = _a;
    final now = widget.now ?? DateTime.now();
    final day = DateTime.tryParse(a.date);
    final today = day != null && DateUtils.isSameDay(day, now);
    final manage = _args.canManage && a.isOpen;
    final org = a.organizationName ?? '';
    final children = <Widget>[
      if (a.status == 'PENDING_PAYMENT')
        UiNotice(
          tone: UiTone.warning,
          icon: Icons.credit_card_rounded,
          title: _price == null
              ? 'Falta pagar para confirmarla'
              : 'Falta pagar $_price para confirmarla',
          body: 'Tu horario está apartado. La cita se confirma en cuanto se acredite el pago.',
          action: _args.canManage
              ? UiButton(
                  label: payLabel(_price),
                  icon: Icons.credit_card_rounded,
                  size: UiButtonSize.sm,
                  onPressed: () => startAppointmentPayment(context, a, patientId: _args.patientId),
                )
              : null,
        ),
      if (a.status == 'SCHEDULED')
        const UiNotice(
          tone: UiTone.info,
          icon: Icons.hourglass_top_rounded,
          title: 'Falta que la clínica la confirme',
          body: 'Tu horario está apartado mientras tanto.',
        ),
      if (isJoinableVideo(a))
        UiNotice(
          tone: UiTone.info,
          icon: Icons.videocam_outlined,
          title: today ? 'Tu videoconsulta es hoy' : 'La sala se abre poco antes de la hora',
          body: today
              ? 'Entra desde aquí a las ${a.time}.'
              : 'Entra desde aquí o desde el inicio el día de la cita.',
          action: today
              ? UiButton(
                  label: 'Entrar a la sala',
                  icon: Icons.videocam_outlined,
                  size: UiButtonSize.sm,
                  onPressed: () => joinVideoRoom(
                    context,
                    serviceLocator<TelemedicineRepository>().joinAsSubject(
                      a.appointmentId,
                      patientId: _args.patientId,
                    ),
                  ),
                )
              : null,
        ),
      UiCard(
        child: UiDataGrid(
          children: [
            UiDatum(label: 'Médico', value: a.doctorLabel, wide: true),
            UiDatum(label: 'Servicio', value: _service(), wide: _price == null),
            if (_price != null) UiDatum(label: 'Costo', value: _price),
            if (_args.patientName != null)
              UiDatum(label: 'Paciente', value: _args.patientName, wide: true),
            if (org.isNotEmpty) UiDatum(label: 'Clínica', value: org, wide: true),
            UiDatum(label: 'Motivo', value: a.reason, wide: true, emptyLabel: 'Sin motivo'),
          ],
        ),
      ),
      AppointmentNotificationsTimeline.subject(
        key: ValueKey('avisos-${a.appointmentId}-${a.version}'),
        appointmentId: a.appointmentId,
        patientId: _args.patientId,
      ),
      if (manage)
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            UiButton(
              label: 'Cambiar fecha u hora',
              icon: Icons.edit_calendar_outlined,
              variant: UiButtonVariant.secondary,
              onPressed: _busy ? null : _reschedule,
            ),
            UiPressable(
              onTap: _busy ? null : _cancel,
              focusRadius: ui.shape.pillRadius,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Text(
                  'Cancelar cita',
                  style: ui.text.item.copyWith(fontSize: 15, color: ui.colors.danger),
                ),
              ),
            ),
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 22),
          child,
        ],
      ],
    );
  }
}
