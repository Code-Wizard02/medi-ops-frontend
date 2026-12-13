import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show momentLabel;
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

/// La pauta de un renglón, sin el nombre: «1 tableta · Oral · Cada 24 horas · 30 días».
String medicationSchedule(MedicationLine m) =>
    [m.dose, m.route, m.frequency, m.duration].where((s) => s.trim().isNotEmpty).join(' · ');

/// El nombre de un renglón con su presentación: «Losartán Tabletas 50 mg».
String medicationName(MedicationLine m) =>
    [m.name, m.presentation].where((s) => s.trim().isNotEmpty).join(' ');

/// Una receta en la ficha: medicamentos, pauta, indicaciones, quién y cuándo, y su código.
class PrescriptionItem extends StatelessWidget {
  const PrescriptionItem({
    super.key,
    required this.rx,
    required this.now,
    this.onPdf,
    this.onCancel,
  });

  final Prescription rx;
  final DateTime now;
  final VoidCallback? onPdf;

  /// Sólo para quien la firmó y mientras esté vigente.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final meds = rx.medications;
    final single = meds.length == 1;
    final error = ui.text.support.copyWith(color: ui.colors.danger);
    final lines = <Widget>[
      if (!single)
        for (final m in meds)
          Text('${medicationName(m)}: ${medicationSchedule(m)}', style: ui.text.support),
      if (rx.instructions.isNotEmpty)
        Text('Indicaciones: ${rx.instructions}', style: ui.text.support),
      if (rx.isCancelled)
        Text(
          [
            'Cancelada ${momentLabel(rx.cancelledAt, now)}',
            if ((rx.cancelReason ?? '').isNotEmpty) '«${rx.cancelReason}»',
          ].join(' · '),
          style: error,
        ),
    ];
    return UiListItem(
      title: meds.isEmpty ? 'Receta' : meds.map(medicationName).join(', '),
      trailing: rx.isCancelled
          ? const UiStatusChip('Cancelada')
          : const UiStatusChip('Vigente', tone: UiTone.success),
      detail: single ? medicationSchedule(meds.first) : null,
      body: lines.isEmpty
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: lines),
      // El código no se parte en el guion.
      meta:
          '${momentLabel(rx.issuedAt, now)} · ${rx.doctorLabel} · '
          'Código ${rx.code.replaceAll('-', '‑')}',
      footer: [
        if (onPdf != null)
          UiButton(
            label: 'Ver PDF',
            icon: Icons.description_outlined,
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            onPressed: onPdf,
          ),
        if (onCancel != null)
          UiButton(
            label: 'Cancelar receta',
            icon: Icons.block_rounded,
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            onPressed: onCancel,
          ),
      ],
    );
  }
}

/// Emitir una receta en una hoja: cada campo con su etiqueta, varios medicamentos.
Future<PrescriptionInput?> showIssuePrescriptionSheet(BuildContext context, String patientName) =>
    showUiSheet<PrescriptionInput>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => IssuePrescriptionSheet(patientName: patientName),
    );

class IssuePrescriptionSheet extends StatefulWidget {
  const IssuePrescriptionSheet({super.key, required this.patientName});

  final String patientName;

  @override
  State<IssuePrescriptionSheet> createState() => _IssuePrescriptionSheetState();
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

class _IssuePrescriptionSheetState extends State<IssuePrescriptionSheet> {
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

  /// Por qué todavía no se puede emitir; null si ya se puede.
  String? get _missing {
    if (_filled.isEmpty) return 'Escribe al menos un medicamento';
    final l = _filled.firstWhere((l) => !l.complete, orElse: () => _filled.first);
    if (l.complete) return null;
    if (l.name.text.trim().isEmpty) return 'Escribe el nombre del medicamento';
    if (l.dose.text.trim().isEmpty) return 'Escribe la dosis';
    return 'Escribe la frecuencia';
  }

  Widget _line(int i, _LineControllers l) {
    final ui = context.ui;
    void changed(String _) => setState(() {});
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    );
    return UiCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Medicamento ${i + 1}', style: ui.text.item)),
              if (_lines.length > 1)
                IconButton(
                  tooltip: 'Quitar medicamento ${i + 1}',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: ui.colors.textSecondary,
                  ),
                  onPressed: () => setState(() => _lines.removeAt(i).dispose()),
                ),
            ],
          ),
          const SizedBox(height: 10),
          UiField(
            label: 'Medicamento',
            required: true,
            controller: l.name,
            hint: 'Ej. Losartán',
            autofocus: i == 0,
            onChanged: changed,
          ),
          const SizedBox(height: 12),
          UiField(
            label: 'Presentación',
            controller: l.presentation,
            hint: 'Ej. Tabletas 50 mg',
            onChanged: changed,
          ),
          const SizedBox(height: 12),
          pair(
            UiField(
              label: 'Dosis',
              required: true,
              controller: l.dose,
              hint: 'Ej. 1 tableta',
              onChanged: changed,
            ),
            UiField(label: 'Vía', controller: l.route, hint: 'Ej. Oral', onChanged: changed),
          ),
          const SizedBox(height: 12),
          pair(
            UiField(
              label: 'Frecuencia',
              required: true,
              controller: l.frequency,
              hint: 'Ej. Cada 24 horas',
              onChanged: changed,
            ),
            UiField(
              label: 'Duración',
              controller: l.duration,
              hint: 'Ej. 30 días',
              onChanged: changed,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final missing = _missing;
    return UiSheet(
      title: 'Emitir receta',
      subtitle: widget.patientName,
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Emitir receta',
          icon: Icons.medication_outlined,
          expand: !wide,
          reason: missing,
          onPressed: missing == null
              ? () => Navigator.of(context).pop(
                  PrescriptionInput([
                    for (final l in _filled) l.toLine(),
                  ], _instructions.text.trim()),
                )
              : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, l) in _lines.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            _line(i, l),
          ],
          if (_lines.length < _maxLines) ...[
            const SizedBox(height: 12),
            UiButton(
              label: 'Agregar otro medicamento',
              icon: Icons.add_rounded,
              variant: UiButtonVariant.secondary,
              expand: true,
              onPressed: () => setState(() => _lines.add(_LineControllers())),
            ),
          ],
          const SizedBox(height: 20),
          UiField(
            label: 'Indicaciones generales',
            controller: _instructions,
            lines: 2,
            hint: 'Ej. Tomar por la mañana',
            help: 'Aparecen en la receta que recibe el paciente.',
          ),
          const SizedBox(height: 20),
          const UiNotice(
            tone: UiTone.neutral,
            icon: Icons.lock_outline_rounded,
            body:
                'Una receta emitida no se edita: para corregirla se cancela y se emite otra. '
                'Lleva un código con el que la farmacia verifica que sigue vigente.',
          ),
        ],
      ),
    );
  }
}

/// Cancelar una receta propia, con motivo (HU-040). Devuelve el motivo.
Future<String?> showCancelPrescriptionSheet(BuildContext context, Prescription rx) =>
    showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CancelPrescriptionSheet(rx: rx),
    );

class _CancelPrescriptionSheet extends StatefulWidget {
  const _CancelPrescriptionSheet({required this.rx});

  final Prescription rx;

  @override
  State<_CancelPrescriptionSheet> createState() => _CancelPrescriptionSheetState();
}

class _CancelPrescriptionSheetState extends State<_CancelPrescriptionSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final ok = _reason.text.trim().length >= 3;
    final rx = widget.rx;
    final what = rx.medications.isEmpty ? '' : ' de ${rx.medications.first.name}';
    return UiSheet(
      title: '¿Cancelar la receta$what?',
      subtitle: 'Código ${rx.code}',
      actions: [
        UiButton(
          label: 'Mantener receta',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Cancelar receta',
          variant: UiButtonVariant.danger,
          expand: !wide,
          reason: ok ? null : 'Escribe el motivo',
          onPressed: ok ? () => Navigator.of(context).pop(_reason.text.trim()) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Dejará de ser válida y la verificación pública mostrará que se canceló y por qué. '
            'No se puede deshacer.',
            style: context.ui.text.body,
          ),
          const SizedBox(height: 16),
          UiField(
            label: 'Motivo',
            required: true,
            controller: _reason,
            hint: 'Por ejemplo, se cambia la dosis',
            onChanged: (_) => setState(() {}),
            autofocus: true,
          ),
        ],
      ),
    );
  }
}
