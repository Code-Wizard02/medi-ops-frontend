import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show openSignedUrl;
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';
import 'prescription_widgets.dart';

/// Recetas del paciente o de su representado, por organización (HU-039).
///
/// [patientId] null es el propio expediente; con un patientId es el de un representado
/// y el servidor exige `viewPrescriptions` al tutor.
class SubjectPrescriptionsSection extends StatefulWidget {
  const SubjectPrescriptionsSection({super.key, this.patientId, this.now});

  final String? patientId;
  final DateTime? now;

  @override
  State<SubjectPrescriptionsSection> createState() => _SubjectPrescriptionsSectionState();
}

class _SubjectPrescriptionsSectionState extends State<SubjectPrescriptionsSection> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  AppResult<List<SubjectPrescriptionGroup>>? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.forSubject(patientId: widget.patientId);
    if (mounted) setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final now = widget.now ?? DateTime.now();
    final result = _result;
    if (result == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (result case FailureResult(failure: final f)) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar las recetas',
        body: f.message,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _result = null);
            _load();
          },
        ),
      );
    }
    final groups = switch (result) {
      Success(value: final g) => [
        for (final x in g)
          if (x.prescriptions.isNotEmpty) x,
      ],
      FailureResult() => const <SubjectPrescriptionGroup>[],
    };
    if (groups.isEmpty) {
      return const UiCard(
        child: UiEmptyState(
          icon: Icons.medication_outlined,
          title: 'Aún no hay recetas',
          body: 'Las que te emita tu médico quedan aquí, con su código y su PDF.',
        ),
      );
    }
    final many = groups.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Documento informativo, sin validez oficial. En la farmacia pueden comprobarla '
          'con su código.',
          style: ui.text.meta,
        ),
        const SizedBox(height: 12),
        for (final (i, g) in groups.indexed) ...[
          if (i > 0) const SizedBox(height: 20),
          if (many) ...[
            Text(
              g.organizationName.isNotEmpty ? g.organizationName : 'Clínica',
              style: ui.text.section.copyWith(fontSize: 16),
            ),
            const SizedBox(height: 10),
          ],
          UiItemList(
            children: [
              for (final rx in g.prescriptions)
                PrescriptionItem(
                  rx: rx,
                  now: now,
                  onPdf: rx.isCancelled
                      ? null
                      : () => openSignedUrl(
                          context,
                          _repo.subjectPdf(rx.prescriptionId, patientId: widget.patientId),
                        ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
