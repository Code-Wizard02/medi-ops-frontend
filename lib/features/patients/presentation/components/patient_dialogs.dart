import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../domain/patient_models.dart';

/// Organización activa del contexto (D-07): la API la vuelve a validar en cada petición.
String? activeOrganizationId(BuildContext context) {
  final state = context.read<OrganizationsCubit>().state;
  if (state is ActiveOrganizationLoaded) return state.organizationId;
  if (state is OrganizationLoaded) return state.organization.id;
  return null;
}

void toast(BuildContext context, String message, {bool error = false}) {
  showUiToast(
    context,
    message,
    icon: error ? Icons.error_outline_rounded : Icons.check_rounded,
    accent: error ? context.ui.colors.danger : null,
  );
}

const documentTypes = {
  'CURP': 'CURP',
  'INE': 'INE',
  'PASAPORTE': 'Pasaporte',
  'RFC': 'RFC',
  'OTRO': 'Otro',
};

const sexLabels = {'F': 'Femenino', 'M': 'Masculino', 'X': 'Otro / no especifica'};

/// Por qué se parecen dos fichas (HU-008c).
const duplicateReasonLabels = {
  'MISMO_NOMBRE': 'Mismo nombre',
  'MISMA_FECHA_NACIMIENTO': 'Misma fecha de nacimiento',
  'MISMO_TELEFONO': 'Mismo teléfono',
  'MISMO_CORREO': 'Mismo correo',
};

const _months = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// «1 jun 1985».
String birthLabel(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// «14 dic 2026, 10:05».
String momentLabel(DateTime d) {
  final l = d.toLocal();
  return '${birthLabel(l)}, ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// «36 años» (o «1 año»).
String ageLabel(DateTime birth) {
  final age = ageOf(birth);
  return '$age año${age == 1 ? '' : 's'}';
}

/// «36 años · nació el 15 mar 1990».
String bornLabel(DateTime birth) => '${ageLabel(birth)} · nació el ${birthLabel(birth)}';

/// `AAAA-MM-DD`, como lo espera la API.
String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Pide la fecha de nacimiento con el calendario abierto en años.
Future<DateTime?> pickBirthDate(BuildContext context, DateTime? current, {DateTime? now}) {
  final today = now ?? DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: current ?? DateTime(today.year - 30, 1, 1),
    firstDate: DateTime(1900),
    lastDate: today,
    initialDatePickerMode: current == null ? DatePickerMode.year : DatePickerMode.day,
    helpText: 'Fecha de nacimiento',
  );
}

/// Hoja para elegir una opción de una lista corta. Con [emptyLabel], la primera opción
/// es «ninguna» y devuelve una cadena vacía.
Future<String?> pickOption(
  BuildContext context, {
  required String title,
  required Map<String, String> options,
  String? selected,
  String? emptyLabel,
}) {
  final entries = {'': ?emptyLabel, ...options};
  return showUiSheet<String>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (sheetContext) => UiSheet(
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in entries.entries)
            UiListItem(
              title: e.value,
              trailing: e.key == (selected ?? '')
                  ? Icon(Icons.check_rounded, size: 20, color: sheetContext.ui.colors.primary)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(e.key),
            ),
        ],
      ),
    ),
  );
}

/// Pide un motivo obligatorio antes de confirmar una decisión (HU-011b, HU-008b, HU-008c,
/// interconsultas). Los botones dicen el verbo completo: [confirm] y [keep].
Future<String?> askReason(
  BuildContext context, {
  required String title,
  String? body,
  required String confirm,
  String keep = 'Volver',
  bool danger = false,
  IconData? icon,
  String label = 'Motivo',
  String? hint,
  String? help,
  int minLength = 3,
}) {
  final reason = TextEditingController();
  return showUiDialog<String>(
    context: context,
    useRootNavigator: true,
    builder: (dctx) => StatefulBuilder(
      builder: (dctx, setState) {
        final text = reason.text.trim();
        return UiConfirmDialog(
          title: title,
          body: body,
          icon: icon,
          danger: danger,
          content: UiField(
            label: label,
            controller: reason,
            hint: hint,
            help: help ?? 'Al menos $minLength letras.',
            lines: 2,
            required: true,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          confirmLabel: confirm,
          keepLabel: keep,
          onConfirm: text.length < minLength ? null : () => Navigator.of(dctx).pop(text),
          onKeep: () => Navigator.of(dctx).pop(),
        );
      },
    ),
  );
}

/// Valida el número de un documento; null si está bien o vacío.
String? documentError(String type, String number) {
  final clean = number.trim();
  if (clean.isEmpty) return null;
  if (type == 'CURP' && clean.length != 18) return 'La CURP tiene 18 caracteres.';
  if (clean.length < 4) return 'El número es demasiado corto.';
  return null;
}

/// Valida un teléfono opcional: de 10 a 15 dígitos.
String? phoneError(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (phone.trim().isEmpty) return null;
  return digits.length < 10 || digits.length > 15 ? 'Escribe 10 dígitos o la lada con +.' : null;
}

/// Valida un correo opcional.
String? emailError(String email, {bool required = false}) {
  final t = email.trim();
  if (t.isEmpty) return required ? 'Escribe el correo.' : null;
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Revisa el correo.';
}

/// Convierte lo que se escribe en mayúsculas (CURP, RFC, pasaporte).
class UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// Tipo y número de documento en una fila: el tipo se elige en una hoja.
class DocumentFields extends StatelessWidget {
  const DocumentFields({
    super.key,
    required this.type,
    required this.onType,
    required this.controller,
    this.onChanged,
    this.error,
    this.help,
    this.enabled = true,
  });

  final String type;
  final ValueChanged<String> onType;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? error;
  final String? help;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 124,
          child: UiSelectField(
            label: 'Documento',
            value: documentTypes[type] ?? type,
            onTap: !enabled
                ? null
                : () async {
                    final picked = await pickOption(
                      context,
                      title: 'Documento',
                      options: documentTypes,
                      selected: type,
                    );
                    if (picked != null && picked.isNotEmpty) onType(picked);
                  },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: UiField(
            label: 'Número',
            controller: controller,
            hint: type == 'CURP' ? '18 caracteres' : null,
            help: help,
            error: error,
            enabled: enabled,
            inputFormatters: [UpperCaseFormatter()],
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// Encabezado de un grupo de campos en una hoja: «Quién es», «Cómo contactarlo · Opcional».
class FieldGroupTitle extends StatelessWidget {
  const FieldGroupTitle(this.title, {super.key, this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        header: true,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: title, style: ui.text.item.copyWith(fontSize: 15)),
              if (note != null) TextSpan(text: '   $note', style: ui.text.meta),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chips de por qué se parecen dos fichas.
class DuplicateReasons extends StatelessWidget {
  const DuplicateReasons(this.reasons, {super.key});

  final List<String> reasons;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final r in reasons) UiStatusChip(duplicateReasonLabels[r] ?? r, tone: UiTone.warning),
      ],
    ),
  );
}
