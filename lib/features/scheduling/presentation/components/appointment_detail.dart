import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show formatDateTime;
import '../../../notifications/presentation/components/appointment_notifications_timeline.dart';
import '../../../payments/presentation/components/payment_widgets.dart'
    show StaffAppointmentPaymentPanel;
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show StaffVideoRoomPanel;
import '../../../telemedicine/domain/telemedicine_models.dart' show formatClock;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../pages/agenda_page.dart' show StaffScope;
import 'availability_sheets.dart' show fechaLarga, fechaEnFrase;
import 'scheduling_widgets.dart';

/* ───────────── Reglas de la cita (HU-033) ───────────── */

/// Pasar a sala y atender se admiten desde una hora antes del inicio; «No asistió», desde el
/// inicio. Son las mismas ventanas que valida el servidor.
const kAppointmentEarly = Duration(hours: 1);

/// El siguiente paso de la cita para quien la ve, con la hora desde la que se admite.
class AppointmentStep {
  const AppointmentStep(this.action, this.label, this.icon, {this.from});

  /// `CONFIRM`, `CHECK_IN` o `ATTEND`.
  final String action;
  final String label;
  final IconData icon;

  /// Desde cuándo lo admite el servidor; `null`: en cualquier momento.
  final DateTime? from;

  bool availableAt(DateTime now) => from == null || !now.isBefore(from!);
}

bool isVideo(Appointment a) => a.modality == 'VIDEOCONSULTA';

AppointmentStep? nextStep(Appointment a, AppointmentPermissions p) {
  final allowed = {for (final (action, _) in p.actionsFor(a)) action};
  final early = a.start?.subtract(kAppointmentEarly);
  if (allowed.contains('CONFIRM')) {
    return const AppointmentStep('CONFIRM', 'Confirmar la cita', Icons.check_circle_outline);
  }
  // La videoconsulta no pasa por la sala de espera: se atiende directo.
  if (a.status == 'CONFIRMED' && !isVideo(a) && allowed.contains('CHECK_IN')) {
    return AppointmentStep('CHECK_IN', 'Pasar a sala', Icons.meeting_room_outlined, from: early);
  }
  if (allowed.contains('ATTEND') && (a.status == 'IN_ROOM' || isVideo(a))) {
    return AppointmentStep(
      'ATTEND',
      'Marcar atendida',
      Icons.check_circle_outline,
      from: a.status == 'IN_ROOM' ? null : early,
    );
  }
  return null;
}

/// «No asistió» se ofrece sólo desde la hora de inicio: antes el servidor lo rechaza.
bool canMarkNoShow(Appointment a, AppointmentPermissions p, DateTime now) {
  final start = a.start;
  return p.actionsFor(a).any((x) => x.$1 == 'NO_SHOW') && start != null && !now.isBefore(start);
}

/// Reprogramar o cancelar: sólo citas abiertas, por quien gestiona o el propio médico.
bool canChangeAppointment(Appointment a, AppointmentPermissions p) =>
    a.isOpen && (p.manages || p.isOwnDoctor);

String patientLabel(Appointment a) => a.patientName.isNotEmpty ? a.patientName : 'Paciente';

/// «Hoy, viernes 27 de noviembre · 15:00 – 15:30».
String appointmentWhen(Appointment a, {DateTime? now}) {
  final d = DateTime.tryParse(a.date);
  if (d == null) return '${a.date} · ${a.time} – ${a.endTime}';
  final n = now ?? DateTime.now();
  final today = d.year == n.year && d.month == n.month && d.day == n.day;
  final day = today ? 'Hoy, ${fechaEnFrase(d)}' : fechaLarga(d, year: d.year != n.year);
  return '$day · ${a.time} – ${a.endTime}';
}

/// Lo que dice el aviso cuando un paso sale bien.
String stepDoneMessage(String action, Appointment a) => switch (action) {
  'CONFIRM' => 'Cita confirmada',
  'CHECK_IN' => '${patientLabel(a)} pasó a sala',
  'ATTEND' => 'Cita atendida',
  'NO_SHOW' => 'Quedó como no asistida',
  _ => 'Cita actualizada',
};

IconData stepDoneIcon(String action) => switch (action) {
  'CHECK_IN' => Icons.meeting_room_outlined,
  'NO_SHOW' => Icons.person_off_outlined,
  _ => Icons.check_rounded,
};

void showAppointmentError(BuildContext context, String message) => showUiToast(
  context,
  'No se guardó el cambio',
  subtitle: message,
  icon: Icons.error_outline_rounded,
  tone: UiTone.error,
);

/* ───────────── Pasos con confirmación ───────────── */

Future<bool> confirmNoShow(BuildContext context, Appointment a) => showUiConfirm(
  context,
  title: '¿${patientLabel(a)} no asistió?',
  body: 'Queda así en su historial y en el de la cita. Si llega más tarde, puedes reprogramarla.',
  confirmLabel: 'Marcar que no asistió',
  cancelLabel: 'Volver a la cita',
  danger: true,
  icon: Icons.person_off_outlined,
);

/// Hoja para cancelar con un motivo opcional. Devuelve el motivo o `null` si se mantiene.
Future<String?> askCancelReason(BuildContext context, Appointment a) => showUiSheet<String>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => _CancelSheet(appointment: a),
);

class _CancelSheet extends StatefulWidget {
  const _CancelSheet({required this.appointment});

  final Appointment appointment;

  @override
  State<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<_CancelSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.appointment;
    final wide = context.uiWide;
    return UiSheet(
      title: 'Cancelar la cita',
      subtitle: '${patientLabel(a)} · ${appointmentWhen(a)}',
      actions: [
        UiButton(
          label: 'Mantener la cita',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Cancelar la cita',
          variant: UiButtonVariant.danger,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiField(
            label: 'Motivo (opcional)',
            controller: _reason,
            hint: 'Por ejemplo, el médico tiene una urgencia',
            help: 'Se guarda en el historial de la cita.',
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: 16),
          UiNotice(
            icon: Icons.event_repeat_outlined,
            body:
                'Libera las ${a.time} para otra cita. Si el paciente quiere otro horario, mejor '
                'reprograma.',
          ),
        ],
      ),
    );
  }
}

/* ───────────── Vista del detalle ───────────── */

/// Cómo se muestra el detalle: subpantalla propia o panel al lado de la agenda.
enum AppointmentDetailMode { page, panel }

/// Detalle de una cita para el personal (HU-028, HU-033): el siguiente paso como único botón
/// principal, los datos, el expediente, las otras acciones y el historial.
///
/// Ejecuta los cambios aquí mismo y avisa con [onChanged] para que la agenda se recargue.
class AppointmentDetailView extends StatefulWidget {
  const AppointmentDetailView({
    super.key,
    required this.organizationId,
    required this.appointment,
    required this.scope,
    required this.mode,
    this.catalog,
    this.onChanged,
    this.onClose,
    this.backLabel = 'Agenda',
    this.now,
  });

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  final String organizationId;
  final Appointment appointment;
  final StaffScope scope;
  final AppointmentDetailMode mode;

  /// Para reprogramar; si falta se pide al servidor.
  final SchedulingCatalog? catalog;
  final ValueChanged<Appointment>? onChanged;

  /// Regresar (subpantalla) o cerrar el panel.
  final VoidCallback? onClose;
  final String backLabel;

  @override
  State<AppointmentDetailView> createState() => _AppointmentDetailViewState();
}

class _AppointmentDetailViewState extends State<AppointmentDetailView> {
  final _repo = serviceLocator<SchedulingRepository>();
  late Appointment _a = widget.appointment;
  late Future<AppResult<List<AppointmentEvent>>> _events;
  bool _busy = false;

  String get _org => widget.organizationId;

  @override
  void initState() {
    super.initState();
    _events = _repo.events(_org, _a.appointmentId);
    // La de la agenda no trae el motivo ni la versión al día: se pide la completa.
    _repo.appointment(_org, _a.appointmentId).then((r) {
      if (r case Success(value: final full) when mounted) setState(() => _a = full);
    });
  }

  void _applied(Appointment updated, String title, IconData icon, {String? subtitle}) {
    final events = _repo.events(_org, updated.appointmentId);
    setState(() {
      _a = updated;
      _events = events;
    });
    showUiToast(context, title, subtitle: subtitle, icon: icon);
    widget.onChanged?.call(updated);
  }

  Future<void> _run(Future<AppResult<Appointment>> Function() call, String action) async {
    setState(() => _busy = true);
    final result = await call();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final updated):
        _applied(updated, stepDoneMessage(action, updated), stepDoneIcon(action));
      case FailureResult(failure: final f):
        showAppointmentError(context, f.message);
    }
  }

  Future<void> _step(AppointmentStep step) =>
      _run(() => _repo.changeStatus(_org, _a.appointmentId, step.action), step.action);

  Future<void> _noShow() async {
    if (!await confirmNoShow(context, _a) || !mounted) return;
    await _run(() => _repo.changeStatus(_org, _a.appointmentId, 'NO_SHOW'), 'NO_SHOW');
  }

  Future<void> _cancel() async {
    final reason = await askCancelReason(context, _a);
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    final result = await _repo.cancel(_org, _a.appointmentId, reason);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final updated):
        _applied(
          updated,
          'Cita cancelada',
          Icons.event_busy_outlined,
          subtitle: patientLabel(updated),
        );
      case FailureResult(failure: final f):
        showAppointmentError(context, f.message);
    }
  }

  Future<void> _reschedule() async {
    var catalog = widget.catalog;
    if (catalog == null) {
      final r = await _repo.catalog(_org);
      if (!mounted) return;
      if (r case Success(value: final c)) {
        catalog = c;
      } else if (r case FailureResult(failure: final f)) {
        showAppointmentError(context, f.message);
        return;
      }
    }
    final input = await BookingScreen.show(
      context,
      catalog: catalog!,
      reschedule: _a,
      loadSlots: (doctor, date, service) => _repo.slots(_org, doctor, date, service),
    );
    if (input == null || !mounted) return;
    setState(() => _busy = true);
    final result = await _repo.reschedule(
      _org,
      _a.appointmentId,
      input.date,
      input.time,
      input.reason,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final updated):
        _applied(
          updated,
          'Cita reprogramada',
          Icons.event_repeat_outlined,
          subtitle: appointmentWhen(updated),
        );
      case FailureResult(failure: final f):
        showAppointmentError(context, f.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    final perms = widget.scope.permissionsFor(a);
    final now = widget.now?.call() ?? DateTime.now();
    final step = nextStep(a, perms);
    final change = canChangeAppointment(a, perms);
    final noShow = canMarkNoShow(a, perms, now);
    final status = appointmentStatusInfo[a.status] ?? (a.status, UiTone.neutral);
    final statusLine = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        UiStatusChip.fromLabel(status),
        Text(appointmentWhen(a, now: now), style: context.ui.text.support),
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (step != null) ...[
          _StepButton(step: step, now: now, busy: _busy, onPressed: () => _step(step)),
          const SizedBox(height: 24),
        ],
        // Épica 6: la sala de Meet arriba, como la ve el paciente (HU-034, HU-035).
        if (isVideo(a)) ...[
          StaffVideoRoomPanel(
            organizationId: _org,
            appointment: a,
            onChanged: () => widget.onChanged?.call(_a),
          ),
          const SizedBox(height: 24),
        ],
        if (a.status == 'PENDING_PAYMENT') ...[
          const UiNotice(
            tone: UiTone.warning,
            icon: Icons.payments_outlined,
            body: 'Se confirma sola cuando el pago se aprueba; no se confirma a mano.',
          ),
          const SizedBox(height: 24),
        ],
        _Facts(appointment: a, showDoctor: !perms.isOwnDoctor),
        const SizedBox(height: 16),
        UiCard(
          padding: EdgeInsets.zero,
          clip: true,
          child: UiListItem(
            leading: const UiIconBox(icon: Icons.description_outlined, size: 36),
            title: 'Expediente',
            detail: 'Notas, signos y recetas',
            chevron: true,
            onTap: () => context.push('/patients/${a.patientId}'),
          ),
        ),
        // Épica 11: cobro de la cita (HU-055..058).
        if (a.requiresPayment || a.status == 'PENDING_PAYMENT') ...[
          const SizedBox(height: 16),
          StaffAppointmentPaymentPanel(
            organizationId: _org,
            appointment: a,
            canInitiate: widget.scope.manages,
          ),
        ],
        if (change || noShow) ...[
          const SizedBox(height: 28),
          UiSection(
            title: 'Otras acciones',
            child: UiItemList(
              children: [
                if (change)
                  UiListItem(
                    leading: const UiIconBox(
                      icon: Icons.event_repeat_outlined,
                      tone: UiTone.neutral,
                      size: 36,
                    ),
                    title: 'Reprogramar',
                    detail: 'Elige otro horario libre',
                    chevron: true,
                    onTap: _busy ? null : _reschedule,
                  ),
                if (noShow)
                  UiListItem(
                    leading: const UiIconBox(
                      icon: Icons.person_off_outlined,
                      tone: UiTone.neutral,
                      size: 36,
                    ),
                    title: 'No asistió',
                    detail: 'El paciente no llegó',
                    chevron: true,
                    onTap: _busy ? null : _noShow,
                  ),
                if (change)
                  _DangerItem(
                    title: 'Cancelar la cita',
                    detail: 'Libera el horario',
                    onTap: _busy ? null : _cancel,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 28),
        // Épica 9: avisos que se le enviaron al paciente (AP-103).
        AppointmentNotificationsTimeline.staff(
          organizationId: _org,
          appointmentId: a.appointmentId,
        ),
        const SizedBox(height: 28),
        UiSection(
          title: 'Historial',
          child: FutureBuilder<AppResult<List<AppointmentEvent>>>(
            future: _events,
            builder: (context, snap) => Padding(
              padding: const EdgeInsets.all(16),
              child: switch (snap.connectionState == ConnectionState.done ? snap.data : null) {
                null => const Center(child: CircularProgressIndicator()),
                FailureResult(failure: final f) => Text(f.message, style: context.ui.text.support),
                Success(value: final list) when list.isEmpty => Text(
                  'Sin movimientos todavía.',
                  style: context.ui.text.support,
                ),
                Success(value: final list) => _Timeline(events: list),
              },
            ),
          ),
        ),
      ],
    );

    if (widget.mode == AppointmentDetailMode.panel) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(patientLabel(a), style: context.ui.text.screen.copyWith(fontSize: 24)),
              ),
              const SizedBox(width: 8),
              if (widget.onClose != null)
                UiPressable(
                  onTap: widget.onClose,
                  semanticLabel: 'Cerrar el detalle',
                  focusRadius: BorderRadius.circular(18),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: context.ui.colors.surfaceAlt,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: context.ui.colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          statusLine,
          const SizedBox(height: 20),
          body,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiSubpageHeader(
          title: patientLabel(a),
          backLabel: widget.backLabel,
          onBack: widget.onClose ?? () => Navigator.of(context).maybePop(),
          below: statusLine,
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
          child: body,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.step,
    required this.now,
    required this.busy,
    required this.onPressed,
  });

  final AppointmentStep step;
  final DateTime now;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ready = step.availableAt(now);
    return UiButton(
      label: step.label,
      icon: step.icon,
      expand: true,
      loading: busy,
      reason: ready ? null : 'Desde las ${formatClock(step.from)}, una hora antes',
      onPressed: ready && !busy ? onPressed : null,
    );
  }
}

/// Servicio, duración, médico (si no es uno mismo) y motivo.
class _Facts extends StatelessWidget {
  const _Facts({required this.appointment, required this.showDoctor});

  final Appointment appointment;
  final bool showDoctor;

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    final text = context.ui.text;
    Widget fact(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.meta),
        const SizedBox(height: 2),
        Text(value, style: text.body.copyWith(fontWeight: FontWeight.w600)),
      ],
    );
    return UiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: fact('Servicio', a.serviceName.isEmpty ? '—' : a.serviceName)),
              const SizedBox(width: 16),
              Expanded(child: fact('Duración', '${a.durationMin} min')),
            ],
          ),
          if (showDoctor) ...[const SizedBox(height: 14), fact('Médico', a.doctorLabel)],
          const SizedBox(height: 14),
          fact(
            'Motivo de la consulta',
            (a.reason ?? '').trim().isEmpty ? 'Sin motivo registrado' : a.reason!.trim(),
          ),
        ],
      ),
    );
  }
}

class _DangerItem extends StatelessWidget {
  const _DangerItem({required this.title, required this.detail, required this.onTap});

  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiPressable(
      onTap: onTap,
      scale: 0.99,
      focusRadius: BorderRadius.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const UiIconBox(icon: Icons.cancel_outlined, tone: UiTone.error, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ui.text.item.copyWith(color: ui.colors.danger)),
                  const SizedBox(height: 2),
                  Text(detail, style: ui.text.support),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right_rounded, size: 18, color: ui.colors.textTertiary),
          ],
        ),
      ),
    );
  }
}

/// Historial como línea de tiempo; el último movimiento resaltado.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.events});

  final List<AppointmentEvent> events;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Column(
      children: [
        for (final (i, e) in events.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 12,
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == events.length - 1 ? ui.colors.primary : ui.colors.border,
                        ),
                      ),
                      if (i < events.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.only(top: 3),
                            color: ui.colors.border,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < events.length - 1 ? 14 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          eventLabels[e.action] ?? e.action,
                          style: ui.text.item.copyWith(fontSize: 14.5),
                        ),
                        Text(_eventMeta(e), style: ui.text.meta),
                        if (e.previousStart != null && e.newStart != null)
                          Text(
                            'De ${formatDateTime(e.previousStart)} a ${formatDateTime(e.newStart)}',
                            style: ui.text.meta,
                          ),
                        if ((e.reason ?? '').isNotEmpty)
                          Text('Motivo: ${e.reason}', style: ui.text.meta),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _eventMeta(AppointmentEvent e) => [
    formatDateTime(e.at),
    if ((e.actorName ?? '').isNotEmpty) e.actorName!,
    viaLabels[e.via] ?? e.via,
  ].join(' · ');
}
