import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../pages/agenda_page.dart' show StaffScope, openAppointment;
import '../../../../ui/design_system/design_system.dart';
import 'appointment_detail.dart' show appointmentWhen, showAppointmentError;
import 'scheduling_widgets.dart';

/// Citas del paciente en esta organización, en su ficha.
///
/// Recepción ve todas y agenda con cualquier médico; el médico, las suyas y en su
/// agenda. A quien no opera agendas la sección no le aparece.
/// Agenda una cita para el paciente: recepción con cualquier médico; el médico, en su
/// agenda. Devuelve true si se agendó.
Future<bool> bookAppointmentFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  required String patientName,
  required StaffScope scope,
  SchedulingCatalog? catalog,
}) async {
  final repo = serviceLocator<SchedulingRepository>();
  var c = catalog;
  if (c == null) {
    final r = await repo.catalog(organizationId);
    if (!context.mounted) return false;
    switch (r) {
      case Success(value: final v):
        c = v;
      case FailureResult(failure: final f):
        showAppointmentError(context, f.message);
        return false;
    }
  }
  final input = await BookAppointmentDialog.show(
    context,
    catalog: scope.manages
        ? c
        : SchedulingCatalog(
            organizationId: c.organizationId,
            organizationName: c.organizationName,
            timezone: c.timezone,
            confirmation: c.confirmation,
            services: c.services,
            doctors: c.doctors.where((d) => d.userId == scope.userId).toList(),
          ),
    patient: (patientId, patientName),
    findPatients: (_) async => const [],
    loadSlots: (doctor, date, service) => repo.slots(organizationId, doctor, date, service),
  );
  if (input == null || !context.mounted) return false;
  final result = await repo.book(
    organizationId,
    patientId: patientId,
    doctorUserId: input.doctorUserId,
    serviceId: input.serviceId,
    date: input.date,
    time: input.time,
    reason: input.reason,
    modality: input.modality,
    idempotencyKey: IdempotencyKey.generate(),
  );
  if (!context.mounted) return false;
  final ok = switch (result) {
    Success(value: final a) => bookedMessage(a),
    FailureResult() => '',
  };
  return notifyAppointment(context, result, ok);
}

class PatientAppointmentsSection extends StatefulWidget {
  const PatientAppointmentsSection({
    super.key,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.enrollmentActive,
    this.nextOnly = false,
    this.now,
  });

  final String organizationId;
  final String patientId;
  final String patientName;
  final bool enrollmentActive;

  /// Sólo la próxima cita abierta, para el resumen de la ficha.
  final bool nextOnly;

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  @override
  State<PatientAppointmentsSection> createState() => _PatientAppointmentsSectionState();
}

class _PatientAppointmentsSectionState extends State<PatientAppointmentsSection> {
  final _repo = serviceLocator<SchedulingRepository>();
  Future<AppResult<List<Appointment>>>? _future;
  SchedulingCatalog? _catalog;
  StaffScope? _scope;

  @override
  void initState() {
    super.initState();
    _scope = StaffScope.of(context, widget.organizationId);
    if (_scope?.hasAgenda ?? false) {
      _future = _repo.patientAppointments(widget.organizationId, widget.patientId);
      _repo.catalog(widget.organizationId).then((r) {
        if (r case Success(value: final c) when mounted) setState(() => _catalog = c);
      });
    }
  }

  void _reload() =>
      setState(() => _future = _repo.patientAppointments(widget.organizationId, widget.patientId));

  Future<void> _book() async {
    final scope = _scope;
    if (scope == null) return;
    final booked = await bookAppointmentFor(
      context,
      organizationId: widget.organizationId,
      patientId: widget.patientId,
      patientName: widget.patientName,
      scope: scope,
      catalog: _catalog,
    );
    if (booked && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    if (scope == null || !scope.hasAgenda) return const SizedBox.shrink();
    final ui = context.ui;
    final now = widget.now?.call() ?? DateTime.now();
    final canBook = widget.enrollmentActive && _catalog != null;
    Widget message(String text) => Padding(
      padding: const EdgeInsets.all(16),
      child: Text(text, style: ui.text.support),
    );
    return FutureBuilder<AppResult<List<Appointment>>>(
      future: _future,
      builder: (context, snapshot) {
        final result = snapshot.connectionState == ConnectionState.done ? snapshot.data : null;
        var list = switch (result) {
          Success(value: final l) => l,
          _ => const <Appointment>[],
        };
        if (widget.nextOnly) {
          final upcoming = [
            for (final a in list)
              if (_open.contains(a.status) && (a.end ?? a.start ?? now).isAfter(now)) a,
          ]..sort((x, y) => (x.start ?? now).compareTo(y.start ?? now));
          list = upcoming.take(1).toList();
        }
        final Widget child = switch (result) {
          null => const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          FailureResult(failure: final f) => message(f.message),
          _ when list.isEmpty => message(
            widget.nextOnly
                ? 'Sin citas próximas.'
                : scope.manages
                ? 'Sin citas en esta clínica.'
                : 'Sin citas contigo.',
          ),
          _ => UiItemList(
            children: [
              for (final a in list)
                UiListItem(
                  title: appointmentWhen(a, now: now),
                  detail: [
                    modalityLabels[a.modality] ?? a.modality,
                    a.serviceName,
                    if (scope.manages) a.doctorLabel,
                  ].where((s) => s.isNotEmpty).join(' · '),
                  trailing: UiStatusChip.fromLabel(
                    appointmentStatusInfo[a.status] ?? (a.status, UiTone.neutral),
                  ),
                  chevron: true,
                  onTap: () async {
                    final changed = await openAppointment(
                      context,
                      org: widget.organizationId,
                      appointment: a,
                      scope: scope,
                      catalog: _catalog,
                      backLabel: 'Paciente',
                    );
                    if (changed && mounted) _reload();
                  },
                ),
            ],
          ),
        };
        return UiSection(
          title: widget.nextOnly ? 'Próxima cita' : 'Citas',
          bare: true,
          action: canBook && !widget.nextOnly
              ? UiButton(
                  label: 'Agendar',
                  icon: Icons.add_rounded,
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: _book,
                )
              : null,
          child: child is UiItemList ? child : UiCard(padding: EdgeInsets.zero, child: child),
        );
      },
    );
  }
}

const _open = {'SCHEDULED', 'CONFIRMED', 'IN_ROOM'};
