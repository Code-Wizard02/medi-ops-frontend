import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_ui_theme/flutter_ui_theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';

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

String? validateBirthDate(String v) {
  final d = DateTime.tryParse(v.trim());
  if (d == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v.trim())) {
    return 'Usa el formato AAAA-MM-DD';
  }
  if (d.isAfter(DateTime.now())) return 'No puede ser una fecha futura';
  if (d.year < 1900) return 'Fecha no válida';
  return null;
}

Widget _select(
  String label,
  Map<String, String> options,
  String? value,
  ValueChanged<String?> onChanged, {
  String? emptyLabel,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      AppDimensions.gap8,
      ShadSelect<String>(
        initialValue: value ?? '',
        minWidth: 240,
        options: [
          if (emptyLabel != null) ShadOption(value: '', child: Text(emptyLabel)),
          for (final e in options.entries) ShadOption(value: e.key, child: Text(e.value)),
        ],
        selectedOptionBuilder: (context, v) =>
            Text(v.isEmpty ? (emptyLabel ?? '') : options[v] ?? v),
        onChanged: (v) => onChanged(v == null || v.isEmpty ? null : v),
      ),
    ],
  );
}

/// Pide un motivo obligatorio (HU-011, HU-011b, HU-008b, HU-008c, HU-012a).
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String description,
  String confirm = 'Confirmar',
  bool destructive = false,
}) {
  final controller = TextEditingController();
  return showShadDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => ShadDialog(
        title: Text(title),
        description: Text(description),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          if (destructive)
            ShadButton.destructive(
              onPressed: controller.text.trim().length < 3
                  ? null
                  : () => Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(confirm),
            )
          else
            ShadButton(
              onPressed: controller.text.trim().length < 3
                  ? null
                  : () => Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(confirm),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
          child: ShadInput(
            controller: controller,
            placeholder: const Text('Motivo (obligatorio)'),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
    ),
  );
}

// ═════════════════════════ HU-008 · registrar ═════════════════════════
class RegisterPatientDialog extends StatefulWidget {
  const RegisterPatientDialog({super.key, required this.organizationId, required this.repo});

  final String organizationId;
  final PatientsRepository repo;

  /// Devuelve el patientId registrado o el existente que se eligió abrir.
  static Future<String?> show(BuildContext context, String org, PatientsRepository repo) {
    return showShadDialog<String>(
      context: context,
      builder: (_) => RegisterPatientDialog(organizationId: org, repo: repo),
    );
  }

  @override
  State<RegisterPatientDialog> createState() => _RegisterPatientDialogState();
}

class _RegisterPatientDialogState extends State<RegisterPatientDialog> {
  final _form = GlobalKey<ShadFormState>();
  final _name = TextEditingController();
  final _birth = TextEditingController();
  final _docNumber = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  // Una clave por intento de alta: un reintento no registra otro paciente.
  final _key = IdempotencyKey.generate();
  String? _sex;
  String? _docType = 'CURP';
  bool _busy = false;
  List<PatientSummary> _candidates = const [];
  String? _existingId;
  String? _error;

  NewPatient get _data => NewPatient(
        fullName: _name.text.trim(),
        birthDate: _birth.text.trim(),
        sex: _sex,
        documentType: _docNumber.text.trim().isEmpty ? null : _docType,
        documentNumber: _docNumber.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        address: _address.text.trim(),
      );

  Future<void> _submit({bool allowDuplicate = false}) async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.repo.register(
      widget.organizationId,
      _data,
      allowDuplicate ? '$_key-nuevo' : _key,
      allowDuplicate: allowDuplicate,
    );
    if (!mounted) return;
    switch (result) {
      case Success(value: final patientId):
        Navigator.of(context).pop(patientId);
      case FailureResult(failure: final f):
        final failure = f is PatientsFailure ? f : PatientsFailure(f.message);
        setState(() {
          _busy = false;
          _candidates = failure.code == 'POSIBLE_DUPLICADO'
              ? (failure.extra['candidates'] as List<dynamic>? ?? [])
                  .map((c) => PatientSummary.fromJson(c as Map<String, dynamic>))
                  .toList()
              : const [];
          _existingId = failure.code == 'DOCUMENTO_YA_REGISTRADO'
              ? failure.extra['patientId'] as String?
              : null;
          _error = _candidates.isEmpty ? failure.message : null;
        });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_birth.text) ?? DateTime(1990),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      _birth.text =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: const Text('Registrar paciente'),
      description: const Text(
          'Antes de crear la ficha se busca si la persona ya existe en esta organización.'),
      constraints: const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _busy ? null : () => _submit(),
          child: Text(_busy ? 'Registrando…' : 'Registrar'),
        ),
      ],
      child: SingleChildScrollView(
        child: ShadForm(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDimensions.gap8,
              ShadInputFormField(
                controller: _name,
                label: const Text('Nombre completo *'),
                placeholder: const Text('Como aparece en su identificación'),
                validator: (v) => v.trim().length < 3 ? 'Escribe el nombre completo' : null,
              ),
              AppDimensions.gap12,
              ShadInputFormField(
                controller: _birth,
                label: const Text('Fecha de nacimiento *'),
                placeholder: const Text('AAAA-MM-DD'),
                validator: validateBirthDate,
                trailing: ShadIconButton.ghost(
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  onPressed: _pickDate,
                ),
              ),
              AppDimensions.gap12,
              _select('Sexo', sexLabels, _sex, (v) => setState(() => _sex = v),
                  emptyLabel: 'Sin especificar'),
              AppDimensions.gap12,
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 150,
                    child: _select('Documento', documentTypes, _docType,
                        (v) => setState(() => _docType = v ?? 'CURP')),
                  ),
                  AppDimensions.hGap12,
                  Expanded(
                    child: ShadInputFormField(
                      controller: _docNumber,
                      placeholder: const Text('Número (opcional)'),
                      validator: (v) {
                        final clean = v.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
                        if (clean.isEmpty) return null;
                        if (_docType == 'CURP' && clean.length != 18) {
                          return 'La CURP tiene 18 caracteres';
                        }
                        return clean.length < 4 ? 'Documento demasiado corto' : null;
                      },
                    ),
                  ),
                ],
              ),
              AppDimensions.gap12,
              ShadInputFormField(
                controller: _phone,
                label: const Text('Teléfono'),
                placeholder: const Text('10 dígitos o +52…'),
                keyboardType: TextInputType.phone,
                validator: (v) {
                  final digits = v.replaceAll(RegExp(r'\D'), '');
                  if (v.trim().isEmpty) return null;
                  return digits.length < 10 || digits.length > 15
                      ? 'Entre 10 y 15 dígitos'
                      : null;
                },
              ),
              AppDimensions.gap12,
              ShadInputFormField(
                controller: _email,
                label: const Text('Correo'),
                keyboardType: TextInputType.emailAddress,
                validator: (v) => v.trim().isEmpty ||
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
                    ? null
                    : 'Correo no válido',
              ),
              AppDimensions.gap12,
              ShadInputFormField(controller: _address, label: const Text('Dirección')),
              if (_error != null) ...[
                AppDimensions.gap12,
                Text(_error!, style: TextStyle(color: colors.error)),
                if (_existingId != null)
                  ShadButton.link(
                    onPressed: () => Navigator.of(context).pop(_existingId),
                    child: const Text('Abrir la ficha existente'),
                  ),
              ],
              if (_candidates.isNotEmpty) ...[
                AppDimensions.gap16,
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space12),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.4),
                    borderRadius: AppDimensions.borderRadiusMd,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('¿Es alguno de estos pacientes?',
                          style: AppTypography.labelLarge(context)),
                      AppDimensions.gap8,
                      for (final c in _candidates)
                        DialogRow(
                          title: c.fullName,
                          subtitle: 'Nació el ${formatDate(c.birthDate)}',
                          trailing: ShadButton.outline(
                            size: ShadButtonSize.sm,
                            onPressed: () => Navigator.of(context).pop(c.patientId),
                            child: const Text('Abrir ficha'),
                          ),
                        ),
                      AppDimensions.gap8,
                      ShadButton.secondary(
                        onPressed: _busy ? null : () => _submit(allowDuplicate: true),
                        child: const Text('Es otra persona: registrar'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ HU-011 · editar ficha ═════════════════════════
/// Devuelve los cambios y el motivo, o null si se canceló.
class EditPatientDialog extends StatefulWidget {
  const EditPatientDialog({super.key, required this.patient, required this.canEditLegal});

  final Patient patient;
  final bool canEditLegal;

  static Future<(Map<String, dynamic>, String?)?> show(
    BuildContext context,
    Patient patient, {
    required bool canEditLegal,
  }) {
    return showShadDialog<(Map<String, dynamic>, String?)>(
      context: context,
      builder: (_) => EditPatientDialog(patient: patient, canEditLegal: canEditLegal),
    );
  }

  @override
  State<EditPatientDialog> createState() => _EditPatientDialogState();
}

class _EditPatientDialogState extends State<EditPatientDialog> {
  final _form = GlobalKey<ShadFormState>();
  late final _name = TextEditingController(text: widget.patient.fullName);
  late final _birth = TextEditingController(
      text: widget.patient.birthDate.toIso8601String().substring(0, 10));
  late final _docNumber = TextEditingController(text: widget.patient.document?.number ?? '');
  late final _phone = TextEditingController(text: widget.patient.phone ?? '');
  late final _email = TextEditingController(text: widget.patient.email ?? '');
  late final _address = TextEditingController(text: widget.patient.address ?? '');
  late final _reason = TextEditingController();
  late String? _docType = widget.patient.document?.type ?? 'CURP';
  late String? _sex = widget.patient.sex;

  Map<String, dynamic> get _changes {
    final p = widget.patient;
    String? orNull(String v) => v.trim().isEmpty ? null : v.trim();
    final out = <String, dynamic>{};
    if (orNull(_phone.text) != p.phone) out['phone'] = orNull(_phone.text);
    if (orNull(_email.text) != p.email) out['email'] = orNull(_email.text);
    if (orNull(_address.text) != p.address) out['address'] = orNull(_address.text);
    if (_sex != p.sex) out['sex'] = _sex;
    if (widget.canEditLegal) {
      if (_name.text.trim() != p.fullName) out['fullName'] = _name.text.trim();
      if (_birth.text.trim() != p.birthDate.toIso8601String().substring(0, 10)) {
        out['birthDate'] = _birth.text.trim();
      }
      final number = _docNumber.text.trim();
      if (number != (p.document?.number ?? '') || _docType != p.document?.type) {
        out['document'] = number.isEmpty ? null : {'type': _docType, 'number': number};
      }
    }
    return out;
  }

  bool get _legalChange =>
      _changes.keys.any((k) => const {'fullName', 'birthDate', 'document'}.contains(k));

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: const Text('Editar ficha administrativa'),
      description: Text(widget.canEditLegal
          ? 'Cambiar nombre, nacimiento o documento exige un motivo y queda auditado.'
          : 'Puedes actualizar los datos de contacto. La identidad legal la corrige un administrador.'),
      constraints: const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: () {
            if (!(_form.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop((_changes, _reason.text.trim()));
          },
          child: const Text('Guardar'),
        ),
      ],
      child: SingleChildScrollView(
        child: ShadForm(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDimensions.gap8,
              ShadInputFormField(
                controller: _name,
                enabled: widget.canEditLegal,
                label: const Text('Nombre completo'),
                validator: (v) => v.trim().length < 3 ? 'Nombre demasiado corto' : null,
              ),
              AppDimensions.gap12,
              ShadInputFormField(
                controller: _birth,
                enabled: widget.canEditLegal,
                label: const Text('Fecha de nacimiento'),
                validator: validateBirthDate,
              ),
              AppDimensions.gap12,
              if (widget.canEditLegal)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: 150,
                      child: _select('Documento', documentTypes, _docType,
                          (v) => setState(() => _docType = v ?? 'CURP')),
                    ),
                    AppDimensions.hGap12,
                    Expanded(
                      child: ShadInputFormField(
                        controller: _docNumber,
                        placeholder: const Text('Número'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              AppDimensions.gap12,
              _select('Sexo', sexLabels, _sex, (v) => setState(() => _sex = v),
                  emptyLabel: 'Sin especificar'),
              AppDimensions.gap12,
              ShadInputFormField(controller: _phone, label: const Text('Teléfono')),
              AppDimensions.gap12,
              ShadInputFormField(controller: _email, label: const Text('Correo')),
              AppDimensions.gap12,
              ShadInputFormField(controller: _address, label: const Text('Dirección')),
              if (widget.canEditLegal) ...[
                AppDimensions.gap12,
                ShadInputFormField(
                  controller: _reason,
                  label: const Text('Motivo del cambio de identidad'),
                  placeholder: const Text('Obligatorio si cambias nombre, nacimiento o documento'),
                  validator: (v) =>
                      _legalChange && v.trim().length < 3 ? 'Indica el motivo' : null,
                ),
                AppDimensions.gap4,
                Text('Los cambios de contacto no necesitan motivo.',
                    style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ HU-012, HU-012a · representación ═════════════════════════
class GuardianFormDialog extends StatefulWidget {
  const GuardianFormDialog({super.key, this.current});

  /// null: alta (HU-012). Con valor: ajustar permisos, estado o vigencia (HU-012a).
  final Guardian? current;

  static Future<Map<String, dynamic>?> show(BuildContext context, {Guardian? current}) {
    return showShadDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => GuardianFormDialog(current: current),
    );
  }

  @override
  State<GuardianFormDialog> createState() => _GuardianFormDialogState();
}

class _GuardianFormDialogState extends State<GuardianFormDialog> {
  final _form = GlobalKey<ShadFormState>();
  final _email = TextEditingController();
  final _evidence = TextEditingController();
  final _reason = TextEditingController();
  late final _validUntil = TextEditingController(
      text: widget.current?.validUntil?.toIso8601String().substring(0, 10) ?? '');
  String _relation = 'PADRE_MADRE';
  late String _status = widget.current?.status == 'EXPIRED'
      ? 'ACTIVE'
      : (widget.current?.status ?? 'PENDING');
  late final Map<String, bool> _perms = {
    for (final k in guardianPermissionLabels.keys) k: widget.current?.permissions[k] ?? false,
  };

  bool get _isNew => widget.current == null;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: Text(_isNew ? 'Agregar representante' : 'Ajustar representación'),
      description: Text(_isNew
          ? 'El representante debe tener cuenta en MediOps. Crear la relación no concede '
              'permisos: marca sólo los que correspondan.'
          : 'Cada cambio guarda quién lo autorizó, cuándo y por qué.'),
      constraints: const BoxConstraints(maxWidth: 520),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: () {
            if (!(_form.currentState?.validate() ?? false)) return;
            final until = _validUntil.text.trim();
            Navigator.of(context).pop({
              if (_isNew) 'guardianEmail': _email.text.trim(),
              if (_isNew) 'relationType': _relation,
              if (_isNew) 'evidence': _evidence.text.trim(),
              if (!_isNew) 'reason': _reason.text.trim(),
              'status': _status,
              'permissions': _perms,
              if (until.isNotEmpty) 'validUntil': until,
              if (until.isEmpty && !_isNew && widget.current?.validUntil != null)
                'validUntil': null,
            });
          },
          child: Text(_isNew ? 'Agregar' : 'Guardar'),
        ),
      ],
      child: SingleChildScrollView(
        child: ShadForm(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDimensions.gap8,
              if (_isNew) ...[
                ShadInputFormField(
                  controller: _email,
                  label: const Text('Correo de la cuenta del representante *'),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
                      ? null
                      : 'Correo no válido',
                ),
                AppDimensions.gap12,
                _select('Relación', relationTypeLabels, _relation,
                    (v) => setState(() => _relation = v ?? 'OTRO')),
                AppDimensions.gap12,
                ShadInputFormField(
                  controller: _evidence,
                  label: const Text('Evidencia'),
                  placeholder: const Text('Ej. acta de nacimiento folio 123'),
                ),
                AppDimensions.gap12,
              ],
              _select(
                'Estado',
                {
                  if (_isNew || widget.current?.status == 'PENDING') 'PENDING': 'Pendiente',
                  'ACTIVE': 'Activa',
                  if (!_isNew) 'REVOKED': 'Revocada',
                },
                _status,
                (v) => setState(() => _status = v ?? _status),
              ),
              AppDimensions.gap12,
              ShadInputFormField(
                controller: _validUntil,
                label: const Text('Vigente hasta'),
                placeholder: const Text('AAAA-MM-DD (vacío: sin vencimiento)'),
                validator: (v) {
                  if (v.trim().isEmpty) return null;
                  final d = DateTime.tryParse(v.trim());
                  if (d == null) return 'Usa el formato AAAA-MM-DD';
                  final today = DateTime.now();
                  return d.isBefore(DateTime(today.year, today.month, today.day))
                      ? 'No puede estar en el pasado'
                      : null;
                },
              ),
              AppDimensions.gap16,
              Text('Permisos', style: AppTypography.labelLarge(context)),
              AppDimensions.gap8,
              for (final e in guardianPermissionLabels.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppDimensions.space8),
                  child: ShadCheckbox(
                    value: _perms[e.key] ?? false,
                    onChanged: (v) => setState(() => _perms[e.key] = v),
                    label: Text(e.value),
                  ),
                ),
              if (!_isNew) ...[
                AppDimensions.gap8,
                ShadInputFormField(
                  controller: _reason,
                  label: const Text('Motivo *'),
                  validator: (v) => v.trim().length < 3 ? 'Indica el motivo' : null,
                ),
              ],
              if (_isNew) ...[
                AppDimensions.gap4,
                Text('Sin permisos marcados, la relación existe pero no habilita ninguna acción.',
                    style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

const _actionLabels = {
  'CREATED': 'Alta',
  'EXPANDED': 'Ampliación',
  'REDUCED': 'Reducción',
  'REVOKED': 'Revocación',
  'ACTIVATED': 'Activación',
  'UPDATED': 'Actualización',
  'MERGED_IN': 'Consolidación',
  'MERGED_OUT': 'Consolidación (origen)',
};

Future<void> showGuardianHistory(BuildContext context, List<GuardianEvent> events) {
  return showShadDialog<void>(
    context: context,
    builder: (dialogContext) => ShadDialog(
      title: const Text('Historial de la representación'),
      description: const Text('Quién amplió, redujo o revocó y desde cuándo (append-only).'),
      constraints: const BoxConstraints(maxWidth: 520),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cerrar'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in events)
            DialogRow(
              icon: LucideIcons.history,
              title: '${_actionLabels[e.action] ?? e.action} · ${formatDate(e.at.toLocal())}',
              subtitle: [
                if (e.reason.isNotEmpty) 'Motivo: ${e.reason}',
                'Autorizó: ${e.actorName.isNotEmpty ? e.actorName : e.actor}',
              ].join('\n'),
            ),
        ],
      ),
    ),
  );
}


/// Fila para listas dentro de diálogos: ShadDialog no es Material y un ListTile no se pinta.
class DialogRow extends StatelessWidget {
  const DialogRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: colors.textMuted),
            AppDimensions.hGap12,
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.bodyMedium(context)),
                if (subtitle != null)
                  Text(subtitle!,
                      style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
