import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show formatDateTime;
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/scheduling_models.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show TelemedicineTermsNotice;

class AppointmentStatusBadge extends StatelessWidget {
  const AppointmentStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) = appointmentStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

/// Recuadro con borde y título, como las secciones de la ficha.
class SchedulingCard extends StatelessWidget {
  const SchedulingCard({
    super.key,
    required this.title,
    required this.child,
    this.icon = LucideIcons.calendarDays,
    this.action,
    this.subtitle,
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

/// Una cita en una lista: hora, estado y lo que aporte el contexto.
class AppointmentTile extends StatelessWidget {
  const AppointmentTile({
    super.key,
    required this.appointment,
    this.showDate = true,
    this.showPatient = false,
    this.showDoctor = true,
    this.showOrganization = false,
    this.onTap,
    this.trailing,
  });

  final Appointment appointment;
  final bool showDate;
  final bool showPatient;
  final bool showDoctor;
  final bool showOrganization;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final a = appointment;
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final cancelled = a.status == 'CANCELLED';
    final details = [
      a.serviceName,
      modalityLabels[a.modality] ?? a.modality,
      if (showDoctor) a.doctorLabel,
      if (showOrganization && (a.organizationName ?? '').isNotEmpty) a.organizationName!,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadiusMd,
          child: Container(
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              border: Border.all(color: colors.border),
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.time,
                        style: AppTypography.labelLarge(
                          context,
                        ).copyWith(decoration: cancelled ? TextDecoration.lineThrough : null),
                      ),
                      Text(a.endTime, style: muted),
                    ],
                  ),
                ),
                AppDimensions.hGap8,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showDate)
                        Text(formatDay(a.date), style: AppTypography.labelMedium(context)),
                      if (showPatient)
                        Text(
                          a.patientName.isNotEmpty ? a.patientName : a.patientId,
                          style: AppTypography.labelMedium(context),
                        ),
                      Text(details, style: muted),
                      AppDimensions.gap4,
                      AppointmentStatusBadge(a.status),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ agendar y reprogramar ═════════════════════════
/// Lo que elige quien agenda. El servidor vuelve a validar todo (AP-75).
class BookingInput {
  const BookingInput({
    required this.doctorUserId,
    required this.serviceId,
    required this.date,
    required this.time,
    required this.reason,
    this.patientId,
    this.modality,
    this.telemedicineConsent = false,
  });

  final String? patientId;
  final String doctorUserId;
  final String serviceId;
  final String date;
  final String time;
  final String reason;
  final String? modality;

  /// HU-034: quien reserva para sí aceptó las condiciones de la videoconsulta.
  final bool telemedicineConsent;
}

typedef SlotLoader =
    Future<AppResult<List<FreeSlot>>> Function(String doctor, String date, String service);

typedef PatientFinder = Future<List<(String, String)>> Function(String query);

/// Agendar (HU-025) o reprogramar (HU-026): médico, servicio, día y un horario libre.
///
/// Al reprogramar quedan fijos el médico y el servicio de la cita. El personal busca al
/// paciente; el paciente y el tutor agendan para sí o para su representado.
class BookAppointmentDialog extends StatefulWidget {
  const BookAppointmentDialog({
    super.key,
    required this.catalog,
    required this.loadSlots,
    this.findPatients,
    this.patient,
    this.doctorUserId,
    this.reschedule,
    this.requireTelemedicineConsent = false,
  });

  final SchedulingCatalog catalog;
  final SlotLoader loadSlots;
  final PatientFinder? findPatients;
  final (String, String)? patient;
  final String? doctorUserId;
  final Appointment? reschedule;

  /// El paciente o el tutor aceptan las condiciones de la videoconsulta (HU-034).
  final bool requireTelemedicineConsent;

  static Future<BookingInput?> show(
    BuildContext context, {
    required SchedulingCatalog catalog,
    required SlotLoader loadSlots,
    PatientFinder? findPatients,
    (String, String)? patient,
    String? doctorUserId,
    Appointment? reschedule,
    bool requireTelemedicineConsent = false,
  }) => showShadDialog<BookingInput>(
    context: context,
    builder: (_) => BookAppointmentDialog(
      catalog: catalog,
      loadSlots: loadSlots,
      findPatients: findPatients,
      patient: patient,
      doctorUserId: doctorUserId,
      reschedule: reschedule,
      requireTelemedicineConsent: requireTelemedicineConsent,
    ),
  );

  @override
  State<BookAppointmentDialog> createState() => _BookAppointmentDialogState();
}

class _BookAppointmentDialogState extends State<BookAppointmentDialog> {
  final _reason = TextEditingController();
  final _query = TextEditingController();
  (String, String)? _patient;
  List<(String, String)> _found = const [];
  String? _doctor;
  String? _service;
  String? _modality;
  late DateTime _day;
  List<FreeSlot>? _slots;
  String? _time;
  String? _slotError;
  bool _loadingSlots = false;
  bool _termsAccepted = false;

  Appointment? get _moving => widget.reschedule;

  @override
  void initState() {
    super.initState();
    final c = widget.catalog;
    _patient = widget.patient;
    _doctor =
        _moving?.doctorUserId ??
        widget.doctorUserId ??
        (c.doctors.length == 1 ? c.doctors.first.userId : null);
    final services = c.activeServices;
    _service = _moving?.serviceId ?? (services.length == 1 ? services.first.serviceId : null);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _day = _moving != null ? DateTime.tryParse(_moving!.date) ?? tomorrow : tomorrow;
    _fetchSlots();
  }

  Service? get _selectedService =>
      widget.catalog.services.where((s) => s.serviceId == _service).firstOrNull;

  Future<void> _fetchSlots() async {
    if (_doctor == null || _service == null) {
      setState(() => _slots = null);
      return;
    }
    setState(() {
      _loadingSlots = true;
      _time = null;
      _slotError = null;
    });
    final result = await widget.loadSlots(_doctor!, isoDay(_day), _service!);
    if (!mounted) return;
    setState(() {
      _loadingSlots = false;
      switch (result) {
        case Success(value: final slots):
          _slots = slots;
        case FailureResult(failure: final f):
          _slots = const [];
          _slotError = f.message;
      }
    });
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(now) ? now : _day,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    _day = picked;
    await _fetchSlots();
  }

  Future<void> _search() async {
    final finder = widget.findPatients;
    if (finder == null || _query.text.trim().length < 2) return;
    final found = await finder(_query.text.trim());
    if (mounted) setState(() => _found = found);
  }

  /// La modalidad que reservará: la elegida o la primera del servicio.
  bool get _isVideo =>
      _moving == null && (_modality ?? _selectedService?.modalities.firstOrNull) == 'VIDEOCONSULTA';

  bool get _ready =>
      (_patient != null || widget.findPatients == null) &&
      _doctor != null &&
      _service != null &&
      _time != null &&
      _reason.text.trim().length >= 3 &&
      (!_isVideo || !widget.requireTelemedicineConsent || _termsAccepted);

  void _save() {
    Navigator.of(context).pop(
      BookingInput(
        patientId: _patient?.$1,
        doctorUserId: _doctor!,
        serviceId: _service!,
        date: isoDay(_day),
        time: _time!,
        reason: _reason.text.trim(),
        modality: _modality,
        telemedicineConsent: _isVideo && _termsAccepted,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final c = widget.catalog;
    final service = _selectedService;
    final moving = _moving;
    return ShadDialog(
      title: Text(moving != null ? 'Reprogramar cita' : 'Agendar cita'),
      description: Text(
        moving != null
            ? 'Ahora: ${formatDay(moving.date)} a las ${moving.time}. El cambio queda en el '
                  'historial con su motivo.'
            : 'Horarios en la zona de ${c.organizationName.isNotEmpty ? c.organizationName : 'la clínica'}'
                  '${c.timezone.isNotEmpty ? ' (${c.timezone})' : ''}.',
      ),
      constraints: const BoxConstraints(maxWidth: 600),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _ready ? _save : null,
          child: Text(moving != null ? 'Reprogramar' : 'Agendar'),
        ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.findPatients != null) ...[
                Text('Paciente', style: AppTypography.labelMedium(context)),
                AppDimensions.gap4,
                if (_patient != null)
                  Row(
                    children: [
                      Expanded(child: Text(_patient!.$2)),
                      if (widget.patient == null)
                        ShadButton.ghost(
                          size: ShadButtonSize.sm,
                          onPressed: () => setState(() => _patient = null),
                          child: const Text('Cambiar'),
                        ),
                    ],
                  )
                else ...[
                  ShadInput(
                    controller: _query,
                    placeholder: const Text('Nombre del paciente'),
                    onSubmitted: (_) => _search(),
                    trailing: ShadButton.ghost(
                      size: ShadButtonSize.sm,
                      onPressed: _search,
                      child: const Icon(LucideIcons.search, size: 14),
                    ),
                  ),
                  AppDimensions.gap8,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in _found)
                        UiPill(label: p.$2, onPressed: () => setState(() => _patient = p)),
                    ],
                  ),
                ],
                AppDimensions.gap12,
              ],
              if (moving == null) ...[
                Text('Médico', style: AppTypography.labelMedium(context)),
                AppDimensions.gap4,
                if (c.doctors.isEmpty)
                  Text('La organización no tiene médicos activos.', style: muted)
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in c.doctors)
                        UiPill(
                          label: d.label,
                          selected: d.userId == _doctor,
                          onPressed: () {
                            _doctor = d.userId;
                            _fetchSlots();
                          },
                        ),
                    ],
                  ),
                AppDimensions.gap12,
                Text('Servicio', style: AppTypography.labelMedium(context)),
                AppDimensions.gap4,
                if (c.activeServices.isEmpty)
                  Text('La organización todavía no tiene servicios.', style: muted)
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in c.activeServices)
                        UiPill(
                          label: '${s.name} · ${s.durationMin} min',
                          selected: s.serviceId == _service,
                          onPressed: () {
                            _service = s.serviceId;
                            _modality = null;
                            _fetchSlots();
                          },
                        ),
                    ],
                  ),
                if (service != null) ...[
                  AppDimensions.gap4,
                  Text(service.summary, style: muted),
                  if (service.requiresPayment)
                    Text(
                      'Este servicio exige pago: la cita queda con pago pendiente.',
                      style: muted.copyWith(color: colors.warning),
                    ),
                  if (service.modalities.length > 1) ...[
                    AppDimensions.gap8,
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in service.modalities)
                          UiPill(
                            label: modalityLabels[m] ?? m,
                            selected: (_modality ?? service.modalities.first) == m,
                            onPressed: () => setState(() => _modality = m),
                          ),
                      ],
                    ),
                  ],
                ],
                AppDimensions.gap12,
              ],
              Row(
                children: [
                  Text('Día', style: AppTypography.labelMedium(context)),
                  AppDimensions.hGap8,
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    leading: const Icon(LucideIcons.calendar, size: 14),
                    onPressed: _pickDay,
                    child: Text(formatDay(isoDay(_day))),
                  ),
                ],
              ),
              AppDimensions.gap8,
              if (_doctor == null || _service == null)
                Text('Elige médico y servicio para ver los horarios.', style: muted)
              else if (_loadingSlots)
                const Padding(
                  padding: EdgeInsets.all(AppDimensions.space8),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_slotError != null)
                Text(_slotError!, style: muted.copyWith(color: colors.error))
              else if ((_slots ?? const []).isEmpty)
                Text('No hay horarios libres ese día. Prueba otro.', style: muted)
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in _slots!)
                      UiPill(
                        label: s.time,
                        selected: s.time == _time,
                        hPad: 12,
                        vPad: 6,
                        onPressed: () => setState(() => _time = s.time),
                      ),
                  ],
                ),
              AppDimensions.gap12,
              ShadInput(
                controller: _reason,
                placeholder: Text(
                  moving != null
                      ? 'Motivo del cambio (obligatorio)'
                      : 'Motivo de la consulta (obligatorio)',
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_isVideo) ...[
                AppDimensions.gap12,
                TelemedicineTermsNotice(
                  required: widget.requireTelemedicineConsent,
                  accepted: _termsAccepted,
                  onChanged: (v) => setState(() => _termsAccepted = v),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ detalle para el personal ═════════════════════════
/// Qué puede hacer quien abre la cita (HU-033, §9.14). El servidor lo vuelve a validar.
class AppointmentPermissions {
  const AppointmentPermissions({required this.manages, required this.isOwnDoctor});

  final bool manages;
  final bool isOwnDoctor;

  List<(String, String)> actionsFor(Appointment a) {
    final out = <(String, String)>[];
    if (a.status == 'SCHEDULED' && (manages || isOwnDoctor)) out.add(('CONFIRM', 'Confirmar'));
    if (a.status == 'CONFIRMED' && (manages || isOwnDoctor)) out.add(('CHECK_IN', 'Pasar a sala'));
    if ((a.status == 'CONFIRMED' || a.status == 'IN_ROOM') && isOwnDoctor) {
      out.add(('ATTEND', 'Marcar atendida'));
    }
    if ((a.status == 'SCHEDULED' || a.status == 'CONFIRMED') && (manages || isOwnDoctor)) {
      out.add(('NO_SHOW', 'No asistió'));
    }
    return out;
  }
}

enum AppointmentCommand { reschedule, cancel }

/// Detalle de la cita con su historial (HU-028) y las acciones de HU-033.
///
/// Devuelve la acción pedida (CONFIRM…), o reprogramar o cancelar, que resuelve quien
/// abrió el diálogo porque necesitan otro paso.
class AppointmentDetailDialog extends StatelessWidget {
  const AppointmentDetailDialog({
    super.key,
    required this.appointment,
    required this.events,
    required this.permissions,
    this.extra,
  });

  final Appointment appointment;
  final Future<AppResult<List<AppointmentEvent>>> events;
  final AppointmentPermissions permissions;

  /// Lo que otra épica agrega a la cita, como la sala de videoconsulta (Épica 6).
  final Widget? extra;

  static Future<Object?> show(
    BuildContext context, {
    required Appointment appointment,
    required Future<AppResult<List<AppointmentEvent>>> events,
    required AppointmentPermissions permissions,
    Widget? extra,
  }) => showShadDialog<Object>(
    context: context,
    builder: (_) => AppointmentDetailDialog(
      appointment: appointment,
      events: events,
      permissions: permissions,
      extra: extra,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final a = appointment;
    final actions = permissions.actionsFor(a);
    final canChange = a.isOpen && (permissions.manages || permissions.isOwnDoctor);
    return ShadDialog(
      title: Text(a.patientName.isNotEmpty ? a.patientName : 'Cita'),
      description: Text('${formatDay(a.date)} · ${a.time} a ${a.endTime}'),
      constraints: const BoxConstraints(maxWidth: 560),
      actions: [
        if (canChange) ...[
          ShadButton.ghost(
            onPressed: () => Navigator.of(context).pop(AppointmentCommand.cancel),
            child: const Text('Cancelar cita'),
          ),
          ShadButton.outline(
            onPressed: () => Navigator.of(context).pop(AppointmentCommand.reschedule),
            child: const Text('Reprogramar'),
          ),
        ],
        for (final (action, label) in actions)
          ShadButton(onPressed: () => Navigator.of(context).pop(action), child: Text(label)),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 440),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppointmentStatusBadge(a.status),
                  AppDimensions.hGap8,
                  Expanded(
                    child: Text(
                      '${a.serviceName} · ${modalityLabels[a.modality] ?? a.modality} · ${a.doctorLabel}',
                      style: muted,
                    ),
                  ),
                ],
              ),
              if (a.status == 'PENDING_PAYMENT') ...[
                AppDimensions.gap8,
                Text(
                  'Se confirma sola cuando el pago se aprueba; no se confirma a mano.',
                  style: muted.copyWith(color: colors.warning),
                ),
              ],
              AppDimensions.gap12,
              Text('Motivo de la consulta', style: AppTypography.labelMedium(context)),
              Text(a.reason ?? '—'),
              if (extra != null) ...[AppDimensions.gap16, extra!],
              AppDimensions.gap16,
              Text('Historial', style: AppTypography.labelMedium(context)),
              AppDimensions.gap8,
              FutureBuilder<AppResult<List<AppointmentEvent>>>(
                future: events,
                builder: (context, snapshot) =>
                    switch (snapshot.connectionState == ConnectionState.done
                    ? snapshot.data
                    : null) {
                      null => const Center(child: CircularProgressIndicator()),
                      FailureResult(failure: final f) => Text(f.message, style: muted),
                      Success(value: final list) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [for (final e in list) _EventRow(e)],
                      ),
                    },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.e);

  final AppointmentEvent e;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final who = [
      if ((e.actorName ?? '').isNotEmpty) e.actorName!,
      'por ${viaLabels[e.via] ?? e.via}',
    ].join(' ');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 8, color: colors.primary),
          ),
          AppDimensions.hGap8,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${eventLabels[e.action] ?? e.action} · ${formatDateTime(e.at)}',
                  style: AppTypography.labelMedium(context),
                ),
                Text(who, style: muted),
                if (e.previousStart != null && e.newStart != null)
                  Text(
                    'De ${formatDateTime(e.previousStart)} a ${formatDateTime(e.newStart)}',
                    style: muted,
                  ),
                if ((e.reason ?? '').isNotEmpty) Text('Motivo: ${e.reason}', style: muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Avisa el resultado de una operación sobre una cita y dice si salió bien.
bool notifyAppointment(BuildContext context, AppResult<Object?> result, String ok) {
  switch (result) {
    case Success():
      toast(context, ok);
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}

String bookedMessage(Appointment a) => switch (a.status) {
  'PENDING_PAYMENT' => 'Cita agendada. Queda con pago pendiente.',
  'SCHEDULED' => 'Cita agendada. Falta que la clínica la confirme.',
  _ => 'Cita confirmada para el ${formatDay(a.date, weekday: false)} a las ${a.time}.',
};
