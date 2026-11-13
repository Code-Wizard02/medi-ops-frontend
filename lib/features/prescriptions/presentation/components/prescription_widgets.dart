import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../domain/prescription_models.dart';

class PrescriptionStatusBadge extends StatelessWidget {
  const PrescriptionStatusBadge(this.cancelled, {super.key});

  final bool cancelled;

  @override
  Widget build(BuildContext context) => StatusBadge(
    label: cancelled ? 'Cancelada' : 'Vigente',
    type: cancelled ? StatusType.error : StatusType.success,
    showDot: false,
  );
}

/// Una receta en una lista: fecha, quién la firmó, renglones y estado (HU-038..HU-040).
class PrescriptionTile extends StatelessWidget {
  const PrescriptionTile({
    super.key,
    required this.rx,
    this.actions = const [],
    this.showPatient = false,
    this.showOrganization = false,
  });

  final Prescription rx;
  final List<Widget> actions;
  final bool showPatient;
  final bool showOrganization;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final header = [
      formatDateTime(rx.issuedAt),
      if (showPatient && rx.patientName.isNotEmpty) rx.patientName,
      rx.doctorLabel,
      if (showOrganization && rx.organizationName.isNotEmpty) rx.organizationName,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(header, style: AppTypography.labelMedium(context))),
              PrescriptionStatusBadge(rx.isCancelled),
            ],
          ),
          AppDimensions.gap8,
          for (final m in rx.medications)
            Padding(
              padding: const EdgeInsets.only(bottom: AppDimensions.space4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.pill, size: 14, color: colors.primary),
                  AppDimensions.hGap8,
                  Expanded(child: Text(m.summary, style: AppTypography.bodyMedium(context))),
                ],
              ),
            ),
          if (rx.instructions.isNotEmpty) ...[
            AppDimensions.gap4,
            Text(rx.instructions, style: muted),
          ],
          if (rx.isCancelled) ...[
            AppDimensions.gap8,
            Text(
              'Cancelada el ${formatDateTime(rx.cancelledAt)}'
              '${rx.cancelReason != null ? ': ${rx.cancelReason}' : ''}',
              style: AppTypography.bodySmall(context).copyWith(color: colors.error),
            ),
          ],
          AppDimensions.gap8,
          Row(
            children: [
              Expanded(child: SelectableText('Código ${rx.code}', style: muted)),
              ...actions,
            ],
          ),
        ],
      ),
    );
  }
}

/// Lo que captura el médico para emitir (HU-038): renglones estructurados sin catálogo.
class PrescriptionInput {
  const PrescriptionInput(this.medications, this.instructions);

  final List<MedicationLine> medications;
  final String instructions;
}

class IssuePrescriptionDialog extends StatefulWidget {
  const IssuePrescriptionDialog({super.key, required this.patientName});

  final String patientName;

  static Future<PrescriptionInput?> show(BuildContext context, String patientName) =>
      showShadDialog<PrescriptionInput>(
        context: context,
        builder: (_) => IssuePrescriptionDialog(patientName: patientName),
      );

  @override
  State<IssuePrescriptionDialog> createState() => _IssuePrescriptionDialogState();
}

class _LineControllers {
  final name = TextEditingController();
  final presentation = TextEditingController();
  final dose = TextEditingController();
  final route = TextEditingController();
  final frequency = TextEditingController();
  final duration = TextEditingController();

  bool get complete =>
      name.text.trim().isNotEmpty &&
      dose.text.trim().isNotEmpty &&
      frequency.text.trim().isNotEmpty;

  bool get empty =>
      [name, presentation, dose, route, frequency, duration].every((c) => c.text.trim().isEmpty);

  MedicationLine toLine() => MedicationLine(
    name: name.text.trim(),
    presentation: presentation.text.trim(),
    dose: dose.text.trim(),
    route: route.text.trim(),
    frequency: frequency.text.trim(),
    duration: duration.text.trim(),
  );

  void dispose() {
    for (final c in [name, presentation, dose, route, frequency, duration]) {
      c.dispose();
    }
  }
}

class _IssuePrescriptionDialogState extends State<IssuePrescriptionDialog> {
  static const _maxLines = 15;
  final _lines = [_LineControllers()];
  final _instructions = TextEditingController();

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _instructions.dispose();
    super.dispose();
  }

  List<_LineControllers> get _filled => _lines.where((l) => !l.empty).toList();

  bool get _valid => _filled.isNotEmpty && _filled.every((l) => l.complete);

  Widget _field(TextEditingController c, String label, {bool required = false}) => ShadInput(
    controller: c,
    placeholder: Text(required ? '$label *' : label),
    onChanged: (_) => setState(() {}),
  );

  Widget _line(int i, _LineControllers l) {
    final colors = AppColors.of(context);
    Widget pair(Widget a, Widget b) => Row(
      children: [
        Expanded(child: a),
        AppDimensions.hGap8,
        Expanded(child: b),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space12),
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Medicamento ${i + 1}', style: AppTypography.labelMedium(context)),
              ),
              if (_lines.length > 1)
                ShadIconButton.ghost(
                  icon: const Icon(LucideIcons.trash2, size: 16),
                  onPressed: () => setState(() => _lines.removeAt(i).dispose()),
                ),
            ],
          ),
          AppDimensions.gap8,
          pair(_field(l.name, 'Nombre', required: true), _field(l.presentation, 'Presentación')),
          AppDimensions.gap8,
          pair(_field(l.dose, 'Dosis', required: true), _field(l.route, 'Vía')),
          AppDimensions.gap8,
          pair(_field(l.frequency, 'Frecuencia', required: true), _field(l.duration, 'Duración')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTypography.bodySmall(context).copyWith(color: AppColors.of(context).textMuted);
    return ShadDialog(
      title: const Text('Emitir receta'),
      description: Text(
        'Para ${widget.patientName}. La receta no se puede editar: para corregirla se '
        'cancela y se emite otra.',
      ),
      constraints: const BoxConstraints(maxWidth: 640),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _valid
              ? () => Navigator.of(context).pop(
                  PrescriptionInput([
                    for (final l in _filled) l.toLine(),
                  ], _instructions.text.trim()),
                )
              : null,
          child: const Text('Emitir'),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, l) in _lines.indexed) _line(i, l),
              if (_lines.length < _maxLines)
                Align(
                  alignment: Alignment.centerLeft,
                  child: ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    leading: const Icon(LucideIcons.plus, size: 14),
                    onPressed: () => setState(() => _lines.add(_LineControllers())),
                    child: const Text('Agregar medicamento'),
                  ),
                ),
              AppDimensions.gap12,
              ShadTextarea(
                controller: _instructions,
                placeholder: const Text('Indicaciones generales (opcional)'),
                minHeight: 72,
              ),
              AppDimensions.gap8,
              Text('* Nombre, dosis y frecuencia son obligatorios.', style: muted),
            ],
          ),
        ),
      ),
    );
  }
}
