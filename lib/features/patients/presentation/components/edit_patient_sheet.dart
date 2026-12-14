import 'package:flutter/material.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../domain/patient_models.dart';
import 'patient_dialogs.dart';

/// Los cambios a la ficha y el motivo (si se cambió la identidad).
typedef PatientChanges = (Map<String, dynamic> changes, String? reason);

/// Editar datos de la ficha (HU-011).
///
/// El contacto se cambia sin motivo; el nombre, la fecha de nacimiento y el documento piden
/// uno (queda en el historial) y sólo los cambia quien tiene `patients.manage`.
class EditPatientSheet extends StatefulWidget {
  const EditPatientSheet({super.key, required this.patient, required this.canEditLegal, this.now});

  final Patient patient;
  final bool canEditLegal;
  final DateTime? now;

  static Future<PatientChanges?> show(
    BuildContext context,
    Patient patient, {
    required bool canEditLegal,
  }) => showUiSheet<PatientChanges>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    desktopPlacement: UiSheetPlacement.side,
    builder: (_) => EditPatientSheet(patient: patient, canEditLegal: canEditLegal),
  );

  @override
  State<EditPatientSheet> createState() => _EditPatientSheetState();
}

class _EditPatientSheetState extends State<EditPatientSheet> {
  late final Patient _p = widget.patient;
  late final _name = TextEditingController(text: _p.fullName);
  late final _docNumber = TextEditingController(text: _p.document?.number ?? '');
  late final _phone = TextEditingController(text: _p.phone ?? '');
  late final _email = TextEditingController(text: _p.email ?? '');
  late final _address = TextEditingController(text: _p.address ?? '');
  final _reason = TextEditingController();
  late DateTime _birth = _p.birthDate;
  late String _docType = _p.document?.type ?? 'CURP';
  late String? _sex = _p.sex;
  bool _tried = false;

  @override
  void dispose() {
    for (final c in [_name, _docNumber, _phone, _email, _address, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _changes {
    String? orNull(String v) => v.trim().isEmpty ? null : v.trim();
    final out = <String, dynamic>{};
    if (orNull(_phone.text) != _p.phone) out['phone'] = orNull(_phone.text);
    if (orNull(_email.text) != _p.email) out['email'] = orNull(_email.text);
    if (orNull(_address.text) != _p.address) out['address'] = orNull(_address.text);
    if (_sex != _p.sex) out['sex'] = _sex;
    if (widget.canEditLegal) {
      if (_name.text.trim() != _p.fullName) out['fullName'] = _name.text.trim();
      if (isoDate(_birth) != isoDate(_p.birthDate)) out['birthDate'] = isoDate(_birth);
      final number = _docNumber.text.trim();
      if (number != (_p.document?.number ?? '') ||
          (number.isNotEmpty && _docType != _p.document?.type)) {
        out['document'] = number.isEmpty ? null : {'type': _docType, 'number': number};
      }
    }
    return out;
  }

  /// Qué parte de la identidad cambió, para decir por qué se pide el motivo.
  String? get _legalChange {
    final c = _changes;
    if (c.containsKey('fullName')) return 'cambiar el nombre';
    if (c.containsKey('birthDate')) return 'cambiar la fecha de nacimiento';
    if (c.containsKey('document')) return 'cambiar el documento';
    return null;
  }

  String? get _reasonError {
    final why = _legalChange;
    if (!_tried || why == null || _reason.text.trim().length >= 3) return null;
    return 'Escribe el motivo: $why lo requiere.';
  }

  String? get _nameError => _name.text.trim().length < 3 ? 'Escribe el nombre completo.' : null;

  bool get _valid =>
      _nameError == null &&
      documentError(_docType, _docNumber.text) == null &&
      phoneError(_phone.text) == null &&
      emailError(_email.text) == null &&
      (_legalChange == null || _reason.text.trim().length >= 3);

  void _save() {
    setState(() => _tried = true);
    if (!_valid) return;
    final reason = _reason.text.trim();
    Navigator.of(context).pop((_changes, _legalChange == null || reason.isEmpty ? null : reason));
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    final legal = widget.canEditLegal;
    final changed = _changes.isNotEmpty;
    return UiSheet(
      title: 'Editar datos',
      subtitle: 'Los cambios quedan en el historial de la ficha.',
      actionFlex: const [1, 1],
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Guardar cambios',
          reason: !changed
              ? 'Sin cambios'
              : (_tried && !_valid ? 'Revisa los campos marcados' : null),
          onPressed: !changed || (_tried && !_valid) ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!legal) ...[
            const UiNotice(
              tone: UiTone.neutral,
              icon: Icons.lock_outline_rounded,
              body:
                  'El nombre, la fecha de nacimiento y el documento los corrige quien administra '
                  'la clínica.',
            ),
            gap,
          ],
          UiField(
            label: 'Nombre completo',
            controller: _name,
            enabled: legal,
            error: _tried ? _nameError : null,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiSelectField(
            label: 'Fecha de nacimiento',
            value: formatDate(_birth),
            icon: Icons.calendar_today_outlined,
            help: ageLabel(_birth),
            onTap: !legal
                ? null
                : () async {
                    final picked = await pickBirthDate(context, _birth, now: widget.now);
                    if (picked != null) setState(() => _birth = picked);
                  },
          ),
          gap,
          DocumentFields(
            type: _docType,
            onType: (t) => setState(() => _docType = t),
            controller: _docNumber,
            enabled: legal,
            error: _tried ? documentError(_docType, _docNumber.text) : null,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiSelectField(
            label: 'Sexo',
            value: _sex == null ? null : sexLabels[_sex],
            placeholder: 'Sin especificar',
            onTap: () async {
              final picked = await pickOption(
                context,
                title: 'Sexo',
                options: sexLabels,
                selected: _sex,
                emptyLabel: 'Sin especificar',
              );
              if (picked != null) setState(() => _sex = picked.isEmpty ? null : picked);
            },
          ),
          gap,
          UiField(
            label: 'Teléfono',
            controller: _phone,
            error: _tried ? phoneError(_phone.text) : null,
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiField(
            label: 'Correo',
            controller: _email,
            error: _tried ? emailError(_email.text) : null,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiField(
            label: 'Dirección',
            controller: _address,
            lines: 2,
            onChanged: (_) => setState(() {}),
          ),
          if (legal && _legalChange != null) ...[
            gap,
            UiField(
              label: 'Motivo del cambio',
              controller: _reason,
              required: true,
              lines: 2,
              hint: 'Ej. corrección de un error de captura',
              help: 'Lo ve quien consulte el historial de la ficha.',
              error: _reasonError,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ],
      ),
    );
  }
}
