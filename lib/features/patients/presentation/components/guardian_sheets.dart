import 'package:flutter/material.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../domain/patient_models.dart';
import 'patient_dialogs.dart';

/// Los permisos de la representación agrupados y dichos como lo que dejan hacer (HU-012a).
const guardianPermissionGroups = <(String, List<(String, String)>)>[
  (
    'Citas',
    [
      ('viewAppointments', 'Ver sus citas'),
      ('manageAppointments', 'Agendar, cambiar y cancelar citas'),
    ],
  ),
  (
    'Expediente',
    [
      ('viewHistory', 'Ver su historial clínico'),
      ('viewPrescriptions', 'Ver sus recetas'),
      ('recordVitals', 'Registrar signos vitales'),
      ('approveDoctorAccess', 'Aprobar el acceso de un médico'),
    ],
  ),
  (
    'Avisos',
    [
      ('receiveNotifications', 'Recibir sus notificaciones'),
      ('raisePanicAlert', 'Pedir ayuda con el botón de pánico'),
    ],
  ),
];

const _statusLabels = {'PENDING': 'Pendiente', 'ACTIVE': 'Activa', 'REVOKED': 'Revocada'};

/// Agregar un representante (HU-012) o ajustar su representación (HU-012a).
///
/// Devuelve el cuerpo para la API. Al agregar: correo de su cuenta, relación en chips,
/// permisos en tres grupos, evidencia, vigencia y «Activa desde hoy». Al ajustar: estado,
/// permisos, vigencia y el motivo, que queda en el historial.
class GuardianSheet extends StatefulWidget {
  const GuardianSheet({super.key, this.current, this.patientName, this.now});

  /// null: alta. Con valor: ajustar.
  final Guardian? current;
  final String? patientName;
  final DateTime? now;

  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    Guardian? current,
    String? patientName,
  }) => showUiSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    desktopPlacement: UiSheetPlacement.side,
    builder: (_) => GuardianSheet(current: current, patientName: patientName),
  );

  @override
  State<GuardianSheet> createState() => _GuardianSheetState();
}

class _GuardianSheetState extends State<GuardianSheet> {
  final _email = TextEditingController();
  final _evidence = TextEditingController();
  final _reason = TextEditingController();
  String _relation = 'PADRE_MADRE';
  late String _status = switch (widget.current?.status) {
    null => 'ACTIVE',
    'EXPIRED' => 'ACTIVE',
    final s => s,
  };
  late DateTime? _validUntil = widget.current?.validUntil;
  late final Map<String, bool> _perms = {
    for (final k in guardianPermissionLabels.keys) k: widget.current?.permissions[k] ?? false,
  };
  bool _tried = false;

  bool get _isNew => widget.current == null;
  DateTime get _today => widget.now ?? DateTime.now();

  @override
  void dispose() {
    _email.dispose();
    _evidence.dispose();
    _reason.dispose();
    super.dispose();
  }

  String? get _emailError => _tried && _isNew ? emailError(_email.text, required: true) : null;
  String? get _reasonError =>
      _tried && !_isNew && _reason.text.trim().length < 3 ? 'Escribe el motivo del cambio.' : null;

  bool get _valid =>
      _isNew ? emailError(_email.text, required: true) == null : _reason.text.trim().length >= 3;

  void _save() {
    setState(() => _tried = true);
    if (!_valid) return;
    final until = _validUntil;
    Navigator.of(context).pop({
      if (_isNew) 'guardianEmail': _email.text.trim(),
      if (_isNew) 'relationType': _relation,
      if (_isNew) 'evidence': _evidence.text.trim(),
      if (!_isNew) 'reason': _reason.text.trim(),
      'status': _status,
      'permissions': _perms,
      if (until != null) 'validUntil': isoDate(until),
      if (until == null && !_isNew && widget.current?.validUntil != null) 'validUntil': null,
    });
  }

  Future<void> _pickUntil() async {
    final start = DateTime(_today.year, _today.month, _today.day).add(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: _validUntil != null && _validUntil!.isAfter(start) ? _validUntil! : start,
      firstDate: start,
      lastDate: DateTime(_today.year + 30),
      helpText: 'Vigente hasta',
    );
    if (picked != null) setState(() => _validUntil = picked);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final g = widget.current;
    const gap = SizedBox(height: 22);
    final granted = _perms.values.where((v) => v).length;
    final statuses = [if (g?.status == 'PENDING') 'PENDING', 'ACTIVE', 'REVOKED'];
    return UiSheet(
      title: _isNew ? 'Agregar representante' : 'Ajustar a ${g!.guardianName}',
      subtitle: _isNew
          ? '${widget.patientName == null ? '' : 'Para ${widget.patientName}. '}Debe tener cuenta '
                'en MediOps.'
          : '${relationTypeLabels[g!.relationType] ?? g.relationType} · desde el ${formatDate(g.since)}',
      actionFlex: const [1, 1],
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: _isNew ? 'Agregar' : 'Guardar',
          icon: _isNew ? Icons.person_add_alt_rounded : null,
          reason: !_isNew && _reason.text.trim().length < 3
              ? 'Escribe el motivo del cambio'
              : (_tried && !_valid ? 'Revisa los campos marcados' : null),
          onPressed: (!_isNew && _reason.text.trim().length < 3) || (_tried && !_valid)
              ? null
              : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isNew) ...[
            UiField(
              label: 'Correo de su cuenta',
              controller: _email,
              required: true,
              hint: 'nombre@correo.com',
              error: _emailError,
              keyboardType: TextInputType.emailAddress,
              onChanged: (_) => setState(() {}),
            ),
            gap,
            _Label('Relación con el paciente'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in relationTypeLabels.entries)
                  UiPill(
                    label: e.value,
                    selected: _relation == e.key,
                    onPressed: () => setState(() => _relation = e.key),
                  ),
              ],
            ),
            gap,
          ] else ...[
            _Label('Estado'),
            UiSegmentedToggle<String>.raised(
              segments: [for (final s in statuses) UiSegment(value: s, label: _statusLabels[s]!)],
              value: _status,
              onChanged: (s) => setState(() => _status = s),
            ),
            gap,
          ],
          _Label('Qué puede hacer', note: '$granted de ${_perms.length}'),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ui.colors.border),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (group, items)) in guardianPermissionGroups.indexed) ...[
                  if (i > 0) Container(height: 1, color: uiSubtleBorder(ui.colors)),
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 2),
                    child: Text(group.toUpperCase(), style: ui.text.group),
                  ),
                  for (final (key, label) in items)
                    _PermissionRow(
                      label: label,
                      value: _perms[key] ?? false,
                      onChanged: (v) => setState(() => _perms[key] = v),
                    ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
          if (granted == 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Sin permisos queda registrada, pero no le deja hacer nada.',
                style: ui.text.meta,
              ),
            ),
          gap,
          if (_isNew) ...[
            UiField(
              label: 'Evidencia',
              controller: _evidence,
              hint: 'Ej. acta de nacimiento, folio 123',
              help: 'Qué documento revisaste. Opcional.',
            ),
            gap,
          ],
          UiSelectField(
            label: 'Vigente hasta',
            value: _validUntil == null ? null : formatDate(_validUntil!),
            placeholder: 'Sin fecha de fin',
            icon: Icons.calendar_today_outlined,
            help: 'Opcional. Al llegar la fecha deja de tener permisos.',
            onTap: _pickUntil,
          ),
          if (_validUntil != null)
            Align(
              alignment: Alignment.centerLeft,
              child: UiButton(
                label: 'Quitar la fecha de fin',
                variant: UiButtonVariant.text,
                size: UiButtonSize.sm,
                onPressed: () => setState(() => _validUntil = null),
              ),
            ),
          gap,
          if (_isNew)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Activa desde hoy', style: ui.text.item.copyWith(fontSize: 14.5)),
                      Text(
                        'Apágalo si aún falta revisar la evidencia: quedará pendiente.',
                        style: ui.text.meta,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                UiSwitch(
                  value: _status == 'ACTIVE',
                  semanticLabel: 'Activa desde hoy',
                  onChanged: (v) => setState(() => _status = v ? 'ACTIVE' : 'PENDING'),
                ),
              ],
            )
          else
            UiField(
              label: 'Motivo del cambio',
              controller: _reason,
              required: true,
              lines: 2,
              hint: 'Ej. la madre pidió que vea sus recetas',
              help: 'Queda en el historial con tu nombre.',
              error: _reasonError,
              onChanged: (_) => setState(() {}),
            ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: text,
              style: ui.typography.strong(13, weight: FontWeight.w700, color: ui.colors.text),
            ),
            if (note != null) TextSpan(text: '   $note', style: ui.text.meta),
          ],
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiPressable(
      onTap: () => onChanged(!value),
      checked: value,
      semanticLabel: label,
      scale: 1,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Row(
            children: [
              UiCheckBox(value: value),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label, style: ui.text.body.copyWith(color: ui.colors.text)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _eventLabels = {
  'CREATED': 'Alta',
  'EXPANDED': 'Ampliación',
  'REDUCED': 'Reducción',
  'REVOKED': 'Revocación',
  'ACTIVATED': 'Activación',
  'UPDATED': 'Cambio',
  'MERGED_IN': 'Unión de fichas',
  'MERGED_OUT': 'Unión de fichas',
};

const _eventStatus = {
  'PENDING': 'Queda pendiente.',
  'ACTIVE': 'Queda activa.',
  'REVOKED': 'Queda revocada.',
  'EXPIRED': 'Venció.',
};

/// Historial de una representación: cada cambio en una línea de tiempo (HU-012a).
Future<void> showGuardianHistory(
  BuildContext context,
  Guardian guardian,
  List<GuardianEvent> events,
) => showUiSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (sheetContext) {
    final ui = sheetContext.ui;
    final sorted = [...events]..sort((a, b) => b.at.compareTo(a.at));
    return UiSheet(
      title: 'Historial de ${guardian.guardianName}',
      subtitle: 'Cada cambio queda guardado y no se puede borrar.',
      child: sorted.isEmpty
          ? Text('Aún no hay cambios.', style: ui.text.support)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, e) in sorted.indexed)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 12,
                          child: Column(
                            children: [
                              const SizedBox(height: 4),
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: i == 0 ? ui.colors.primary : ui.colors.border,
                                ),
                              ),
                              if (i < sorted.length - 1)
                                Expanded(
                                  child: Container(
                                    width: 1,
                                    margin: const EdgeInsets.symmetric(vertical: 4),
                                    color: ui.colors.border,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _eventLabels[e.action] ?? e.action,
                                        style: ui.text.item,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(momentLabel(e.at), style: ui.text.meta),
                                  ],
                                ),
                                if (_eventStatus[e.status] case final s?)
                                  Text(s, style: ui.text.support.copyWith(color: ui.colors.text)),
                                if (e.reason.isNotEmpty)
                                  Text('Motivo: «${e.reason}»', style: ui.text.support),
                                Text(
                                  'Por ${e.actorName.isNotEmpty ? e.actorName : 'alguien del equipo'}',
                                  style: ui.text.meta,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  },
);
