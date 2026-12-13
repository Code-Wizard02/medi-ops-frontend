import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show openSignedUrl;
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';
import 'prescription_widgets.dart';

/// Emite una receta desde la ficha (HU-038). Devuelve true si se emitió.
Future<bool> issuePrescriptionFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  required String patientName,
}) async {
  final input = await showIssuePrescriptionSheet(context, patientName);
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
      showUiToast(
        context,
        'Receta emitida',
        subtitle: 'Código ${rx.code}',
        icon: Icons.medication_outlined,
      );
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}

/// Recetas del paciente en esta organización, en la pestaña «Tratamiento» (HU-038..HU-040).
///
/// Las lee quien puede leer el expediente; emite el médico con acceso que no sea de sólo
/// lectura, y sólo quien la firmó la cancela, con motivo (§9.15).
class PatientPrescriptionsSection extends StatefulWidget {
  const PatientPrescriptionsSection({
    super.key,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.userId,
    required this.canIssue,
    this.now,
    this.onCount,
  });

  final String organizationId;
  final String patientId;
  final String patientName;
  final String userId;
  final bool canIssue;
  final DateTime Function()? now;

  /// Cuántas hay, al cargar; para el segmento del teléfono.
  final ValueChanged<int>? onCount;

  @override
  State<PatientPrescriptionsSection> createState() => _PatientPrescriptionsSectionState();
}

class _PatientPrescriptionsSectionState extends State<PatientPrescriptionsSection> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  bool _loading = true;
  bool _canRead = false;
  List<Prescription> _items = const [];

  String get _org => widget.organizationId;
  String get _pid => widget.patientId;

  @override
  void initState() {
    super.initState();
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
    widget.onCount?.call(_items.length);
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
    final reason = await showCancelPrescriptionSheet(context, rx);
    if (reason == null || !mounted) return;
    final result = await _repo.cancel(_org, _pid, rx.prescriptionId, reason);
    if (!mounted) return;
    switch (result) {
      case Success():
        showUiToast(context, 'Receta cancelada', icon: Icons.block_rounded);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final now = widget.now?.call() ?? DateTime.now();
    final Widget child;
    if (_loading) {
      child = const UiCard(
        child: Center(
          child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    } else if (!_canRead) {
      child = const UiNotice(
        tone: UiTone.neutral,
        icon: Icons.lock_outline_rounded,
        body: 'Necesitas un acceso vigente al expediente para ver las recetas.',
      );
    } else if (_items.isEmpty) {
      child = UiCard(
        child: UiEmptyState(
          icon: Icons.medication_outlined,
          title: 'Sin recetas',
          body: 'Las recetas de este paciente quedan aquí, con su código de verificación.',
          action: widget.canIssue
              ? UiButton(
                  label: 'Emitir receta',
                  icon: Icons.add_rounded,
                  variant: UiButtonVariant.secondary,
                  onPressed: _issue,
                )
              : null,
        ),
      );
    } else {
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiItemList(
            children: [
              for (final rx in _items)
                PrescriptionItem(
                  rx: rx,
                  now: now,
                  onPdf: () => openSignedUrl(context, _repo.pdf(_org, _pid, rx.prescriptionId)),
                  onCancel: !rx.isCancelled && rx.doctorUserId == widget.userId
                      ? () => _cancel(rx)
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Documento informativo, sin validez oficial.', style: ui.text.meta),
        ],
      );
    }
    return UiSection(
      title: 'Recetas',
      bare: true,
      action: widget.canIssue && _canRead && _items.isNotEmpty
          ? UiButton(
              label: 'Emitir receta',
              icon: Icons.add_rounded,
              variant: UiButtonVariant.text,
              size: UiButtonSize.sm,
              onPressed: _issue,
            )
          : null,
      child: child,
    );
  }
}
