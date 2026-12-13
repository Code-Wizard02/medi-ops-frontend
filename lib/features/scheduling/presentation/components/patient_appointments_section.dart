import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../pages/agenda_page.dart' show StaffScope, openAppointment;
import 'scheduling_widgets.dart';

/// Citas del paciente en esta organización, en su ficha.
///
/// Recepción ve todas y agenda con cualquier médico; el médico, las suyas y en su
/// agenda. A quien no opera agendas la sección no le aparece.
class PatientAppointmentsSection extends StatefulWidget {
  const PatientAppointmentsSection({
    super.key,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.enrollmentActive,
  });

  final String organizationId;
  final String patientId;
  final String patientName;
  final bool enrollmentActive;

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
    final catalog = _catalog, scope = _scope;
    if (catalog == null || scope == null) return;
    final org = widget.organizationId;
    final input = await BookAppointmentDialog.show(
      context,
      catalog: scope.manages
          ? catalog
          : SchedulingCatalog(
              organizationId: catalog.organizationId,
              organizationName: catalog.organizationName,
              timezone: catalog.timezone,
              confirmation: catalog.confirmation,
              services: catalog.services,
              doctors: catalog.doctors.where((d) => d.userId == scope.userId).toList(),
            ),
      patient: (widget.patientId, widget.patientName),
      findPatients: (_) async => const [],
      loadSlots: (doctor, date, service) => _repo.slots(org, doctor, date, service),
    );
    if (input == null || !mounted) return;
    final result = await _repo.book(
      org,
      patientId: widget.patientId,
      doctorUserId: input.doctorUserId,
      serviceId: input.serviceId,
      date: input.date,
      time: input.time,
      reason: input.reason,
      modality: input.modality,
      idempotencyKey: IdempotencyKey.generate(),
    );
    if (!mounted) return;
    final ok = switch (result) {
      Success(value: final a) => bookedMessage(a),
      FailureResult() => '',
    };
    if (notifyAppointment(context, result, ok)) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    if (scope == null || !scope.hasAgenda) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space16),
      child: SchedulingCard(
        title: 'Citas',
        action: widget.enrollmentActive && _catalog != null
            ? ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: _book,
                child: const Text('Agendar'),
              )
            : null,
        child: FutureBuilder<AppResult<List<Appointment>>>(
          future: _future,
          builder: (context, snapshot) =>
              switch (snapshot.connectionState == ConnectionState.done ? snapshot.data : null) {
                null => const Center(child: CircularProgressIndicator()),
                FailureResult(failure: final f) => Text(f.message, style: muted),
                Success(value: final list) when list.isEmpty => Text(
                  scope.manages ? 'Sin citas en esta clínica.' : 'Sin citas contigo.',
                  style: muted,
                ),
                Success(value: final list) => Column(
                  children: [
                    for (final a in list)
                      AppointmentTile(
                        appointment: a,
                        showDoctor: scope.manages,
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
              },
        ),
      ),
    );
  }
}
