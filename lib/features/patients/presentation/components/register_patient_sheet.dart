import 'package:flutter/material.dart';

import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';
import 'patient_dialogs.dart';

/// Lo que devuelve [RegisterPatientSheet]: la ficha creada o la existente que se abrió.
typedef RegisterOutcome = ({String patientId, String name, bool created});

/// Registrar paciente (HU-008).
///
/// Dos grupos con etiquetas del mismo estilo: «Quién es» y «Cómo contactarlo» (opcional).
/// La edad sale al elegir la fecha. Si el documento ya es de otra ficha, el error va en ese
/// campo con la ficha dueña debajo; si hay fichas con el mismo nombre y fecha, la hoja
/// cambia de paso («¿Ya está registrado?») con dos salidas: volver o registrar igual.
class RegisterPatientSheet extends StatefulWidget {
  const RegisterPatientSheet({
    super.key,
    required this.organizationId,
    required this.repo,
    this.now,
  });

  final String organizationId;
  final PatientsRepository repo;
  final DateTime? now;

  static Future<RegisterOutcome?> show(BuildContext context, String org, PatientsRepository repo) =>
      showUiSheet<RegisterOutcome>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        desktopPlacement: UiSheetPlacement.side,
        builder: (_) => RegisterPatientSheet(organizationId: org, repo: repo),
      );

  @override
  State<RegisterPatientSheet> createState() => _RegisterPatientSheetState();
}

class _RegisterPatientSheetState extends State<RegisterPatientSheet> {
  final _name = TextEditingController();
  final _docNumber = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();

  // Una clave por intento de alta: un reintento no registra otro paciente.
  final _key = IdempotencyKey.generate();
  DateTime? _birth;
  String? _sex;
  String _docType = 'CURP';
  bool _tried = false;
  bool _busy = false;
  String? _error;

  /// El documento que el servidor dijo que ya existe, y de quién es.
  String? _takenDocument;
  Patient? _docOwner;
  String? _docOwnerId;

  /// Fichas con el mismo nombre y fecha: si no es null, se muestra ese paso.
  List<Patient>? _twins;

  @override
  void dispose() {
    for (final c in [_name, _docNumber, _phone, _email, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _docKey => '$_docType:${_docNumber.text.trim()}';
  bool get _docTaken => _takenDocument != null && _takenDocument == _docKey;

  String? get _nameError =>
      _tried && _name.text.trim().length < 3 ? 'Escribe el nombre completo.' : null;
  String? get _birthError => _tried && _birth == null ? 'Elige la fecha de nacimiento.' : null;
  String? get _docError => _docTaken
      ? 'Este documento ya está en otra ficha de la clínica.'
      : (_tried ? documentError(_docType, _docNumber.text) : null);
  String? get _phoneError => _tried ? phoneError(_phone.text) : null;
  String? get _emailError => _tried ? emailError(_email.text) : null;

  bool get _valid =>
      _name.text.trim().length >= 3 &&
      _birth != null &&
      documentError(_docType, _docNumber.text) == null &&
      phoneError(_phone.text) == null &&
      emailError(_email.text) == null;

  NewPatient get _data => NewPatient(
    fullName: _name.text.trim(),
    birthDate: isoDate(_birth!),
    sex: _sex,
    documentType: _docNumber.text.trim().isEmpty ? null : _docType,
    documentNumber: _docNumber.text.trim(),
    phone: _phone.text.trim(),
    email: _email.text.trim(),
    address: _address.text.trim(),
  );

  Future<void> _submit({bool allowDuplicate = false}) async {
    setState(() => _tried = true);
    if (!_valid || _docTaken) return;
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
        Navigator.of(context).pop((patientId: patientId, name: _data.fullName, created: true));
      case FailureResult(failure: final f):
        final failure = f is PatientsFailure ? f : PatientsFailure(f.message);
        switch (failure.code) {
          case 'POSIBLE_DUPLICADO':
            final ids = [
              for (final c in (failure.extra['candidatePatientIds'] as List<dynamic>? ?? const []))
                if (c is String) c,
              for (final c in (failure.extra['candidates'] as List<dynamic>? ?? const []))
                if (c is Map && c['patientId'] is String) c['patientId'] as String,
            ];
            final twins = await _records(ids);
            if (!mounted) return;
            setState(() {
              _busy = false;
              _twins = twins;
              if (twins.isEmpty) _error = failure.message;
            });
          case 'DOCUMENTO_YA_REGISTRADO':
            final id = failure.extra['patientId'] as String?;
            final owner = id == null ? const <Patient>[] : await _records([id]);
            if (!mounted) return;
            setState(() {
              _busy = false;
              _takenDocument = _docKey;
              _docOwnerId = id;
              _docOwner = owner.firstOrNull;
            });
          default:
            setState(() {
              _busy = false;
              _error = failure.message;
            });
        }
    }
  }

  Future<List<Patient>> _records(List<String> ids) async {
    final results = await Future.wait([
      for (final id in ids.toSet()) widget.repo.record(widget.organizationId, id),
    ]);
    return [
      for (final r in results)
        if (r case Success(value: final record)) record.patient,
    ];
  }

  void _open(String patientId, String name) =>
      Navigator.of(context).pop((patientId: patientId, name: name, created: false));

  Future<void> _pickBirth() async {
    final picked = await pickBirthDate(context, _birth, now: widget.now);
    if (picked != null) setState(() => _birth = picked);
  }

  Future<void> _pickSex() async {
    final picked = await pickOption(
      context,
      title: 'Sexo',
      options: sexLabels,
      selected: _sex,
      emptyLabel: 'Sin especificar',
    );
    if (picked != null) setState(() => _sex = picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final twins = _twins;
    if (twins != null && twins.isNotEmpty) return _twinsStep(twins);
    const gap = SizedBox(height: 16);
    return UiSheet(
      title: 'Registrar paciente',
      subtitle: 'Antes de crear la ficha revisamos que no exista ya en la clínica.',
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Registrar',
          loading: _busy,
          reason: _docTaken
              ? 'Cambia el documento o abre su ficha'
              : (_tried && !_valid ? 'Revisa los campos marcados' : null),
          onPressed: _docTaken || (_tried && !_valid) ? null : () => _submit(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se registró el paciente',
              body: _error,
            ),
            gap,
          ],
          const FieldGroupTitle('Quién es'),
          UiField(
            label: 'Nombre completo',
            controller: _name,
            required: true,
            help: 'Como aparece en su identificación.',
            error: _nameError,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiSelectField(
            label: 'Fecha de nacimiento',
            value: _birth == null ? null : formatDate(_birth!),
            placeholder: 'Elige la fecha',
            icon: Icons.calendar_today_outlined,
            help: _birth == null ? null : ageLabel(_birth!),
            error: _birthError,
            onTap: _pickBirth,
          ),
          gap,
          UiSelectField(
            label: 'Sexo',
            value: _sex == null ? null : sexLabels[_sex],
            placeholder: 'Sin especificar',
            onTap: _pickSex,
          ),
          gap,
          DocumentFields(
            type: _docType,
            onType: (t) => setState(() => _docType = t),
            controller: _docNumber,
            error: _docError,
            help: 'Opcional. Con él evitamos fichas repetidas.',
            onChanged: (_) => setState(() {}),
          ),
          if (_docTaken) ...[
            const SizedBox(height: 10),
            UiItemList(
              children: [
                UiListItem(
                  leading: UiAvatar(
                    name: _docOwner?.fullName ?? '?',
                    size: 36,
                    tone: UiTone.neutral,
                  ),
                  title: _docOwner?.fullName ?? 'Otra ficha de la clínica',
                  detail: _docOwner == null ? null : bornLabel(_docOwner!.birthDate),
                  footer: [
                    if (_docOwnerId != null)
                      UiButton(
                        label: 'Abrir su ficha',
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: () => _open(_docOwnerId!, _docOwner?.fullName ?? ''),
                      ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 28),
          const FieldGroupTitle('Cómo contactarlo', note: 'Opcional'),
          UiField(
            label: 'Teléfono',
            controller: _phone,
            hint: '55 1234 5678',
            help: '10 dígitos. De otro país, empieza con + y la lada.',
            error: _phoneError,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiField(
            label: 'Correo',
            controller: _email,
            hint: 'nombre@correo.com',
            error: _emailError,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiField(
            label: 'Dirección',
            controller: _address,
            hint: 'Calle, número, colonia y ciudad',
            lines: 2,
          ),
        ],
      ),
    );
  }

  Widget _twinsStep(List<Patient> twins) {
    final birth = _birth!;
    return UiSheet(
      title: '¿Ya está registrado?',
      subtitle: '${_name.text.trim()} · nació el ${birthLabel(birth)}',
      actionFlex: const [1, 1],
      actions: [
        UiButton(
          label: 'Volver a los datos',
          variant: UiButtonVariant.secondary,
          onPressed: _busy ? null : () => setState(() => _twins = null),
        ),
        UiButton(
          label: 'Es otra persona',
          loading: _busy,
          onPressed: () => _submit(allowDuplicate: true),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiNotice(
            tone: UiTone.warning,
            icon: Icons.manage_search_rounded,
            title: twins.length == 1
                ? 'Encontramos una ficha parecida'
                : 'Encontramos ${twins.length} fichas parecidas',
            body:
                'Si es la misma persona, abre su ficha en lugar de crear otra. Las fichas '
                'repetidas no se unen solas.',
          ),
          const SizedBox(height: 16),
          UiItemList(
            children: [
              for (final p in twins)
                UiListItem(
                  leading: UiAvatar(name: p.fullName, size: 36, tone: UiTone.neutral),
                  title: p.fullName,
                  detail: bornLabel(p.birthDate),
                  body: const DuplicateReasons(['MISMO_NOMBRE', 'MISMA_FECHA_NACIMIENTO']),
                  footer: [
                    UiButton(
                      label: 'Abrir su ficha',
                      variant: UiButtonVariant.secondary,
                      size: UiButtonSize.sm,
                      onPressed: () => _open(p.patientId, p.fullName),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
