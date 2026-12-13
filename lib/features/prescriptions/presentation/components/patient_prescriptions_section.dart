import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show openSignedUrl;
import '../../../patients/presentation/components/patient_dialogs.dart' show askReason, toast;
import '../../../scheduling/presentation/components/scheduling_widgets.dart' show SchedulingCard;
import '../../../scheduling/presentation/pages/agenda_page.dart' show StaffScope;
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';
import 'prescription_widgets.dart';

/// Recetas del paciente en esta organización, en su ficha (HU-038, HU-020).
///
/// Las lee quien puede leer el expediente; emite el médico con acceso vigente y sólo
/// quien la firmó la cancela, con motivo (§9.15).
/// Emite una receta desde la ficha (HU-037). Devuelve true si se emitió.
Future<bool> issuePrescriptionFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  required String patientName,
}) async {
  final input = await IssuePrescriptionDialog.show(context, patientName);
  if (input == null || !context.mounted) return false;
  final result = await serviceLocator<PrescriptionsRepository>().issue(
    organizationId,
    patientId,
    medications: input.medications,
    instructions: input.instructions,
    idempotencyKey: IdempotencyKey.generate(),
  );
  if (!context.mounted) return false;
  switch (result) {
    case Success(value: final rx):
      toast(context, 'Receta emitida. Código ${rx.code}.');
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}

class PatientPrescriptionsSection extends StatefulWidget {
  const PatientPrescriptionsSection({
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
  State<PatientPrescriptionsSection> createState() => _PatientPrescriptionsSectionState();
}

class _PatientPrescriptionsSectionState extends State<PatientPrescriptionsSection> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  StaffScope? _scope;
  bool _loading = true;
  bool _canRead = false;
  List<Prescription> _items = const [];

  String get _org => widget.organizationId;
  String get _pid => widget.patientId;

  @override
  void initState() {
    super.initState();
    _scope = StaffScope.of(context, _org);
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.forPatient(_org, _pid);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final page):
          _canRead = true;
          _items = page.items;
        case FailureResult():
          _canRead = false;
          _items = const [];
      }
    });
  }

  Future<void> _issue() async {
    final issued = await issuePrescriptionFor(
      context,
      organizationId: _org,
      patientId: _pid,
      patientName: widget.patientName,
    );
    if (issued && mounted) await _load();
  }

  Future<void> _cancel(Prescription rx) async {
    final reason = await askReason(
      context,
      title: 'Cancelar receta',
      description:
          'La receta quedará cancelada y así lo dirá la verificación pública. '
          'No se puede deshacer.',
      confirm: 'Cancelar receta',
      destructive: true,
    );
    if (reason == null || !mounted) return;
    final result = await _repo.cancel(_org, _pid, rx.prescriptionId, reason);
    if (!mounted) return;
    switch (result) {
      case Success():
        toast(context, 'Receta cancelada.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    if (scope == null || _loading) return const SizedBox.shrink();
    if (!_canRead && !scope.isDoctor) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space16),
      child: SchedulingCard(
        title: 'Recetas',
        icon: LucideIcons.pill,
        subtitle: 'Documento informativo, sin validez oficial.',
        action: scope.isDoctor && _canRead && widget.enrollmentActive
            ? ShadButton(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: _issue,
                child: const Text('Emitir receta'),
              )
            : null,
        child: !_canRead
            ? Text(
                'Necesitas un acceso vigente al expediente para ver y emitir recetas.',
                style: muted,
              )
            : _items.isEmpty
            ? Text('Sin recetas en esta organización.', style: muted)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppDimensions.gap8,
                  for (final rx in _items)
                    PrescriptionTile(
                      rx: rx,
                      actions: [
                        ShadButton.ghost(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.fileDown, size: 14),
                          onPressed: () =>
                              openSignedUrl(context, _repo.pdf(_org, _pid, rx.prescriptionId)),
                          child: const Text('PDF'),
                        ),
                        if (!rx.isCancelled && rx.doctorUserId == scope.userId)
                          ShadButton.ghost(
                            size: ShadButtonSize.sm,
                            onPressed: () => _cancel(rx),
                            child: const Text('Cancelar'),
                          ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}
