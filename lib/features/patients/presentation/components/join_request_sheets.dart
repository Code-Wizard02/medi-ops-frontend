import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/directory_models.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/directory_repository.dart';
import '../../infrastructure/patients_repository.dart';
import '../pages/patients_page.dart' show PatientQuery, NameQuery, ExactQuery;
import 'patient_dialogs.dart';

/// Aprobar una solicitud de alta (HU-008d, AP-145).
///
/// El documento que trae la solicitud (se puede corregir) y si se crea una ficha nueva o se
/// usa una que ya existe, buscándola por nombre o CURP. Si el documento ya es de otra
/// ficha, lo dice en el campo con «Usar esta ficha». Aprobar no vincula su cuenta.
class ApproveJoinRequestSheet extends StatefulWidget {
  const ApproveJoinRequestSheet({
    super.key,
    required this.organizationId,
    required this.request,
    required this.directory,
    required this.patients,
  });

  final String organizationId;
  final PatientJoinRequest request;
  final DirectoryRepository directory;
  final PatientsRepository patients;

  static Future<ApproveJoinRequestResult?> show(
    BuildContext context, {
    required String organizationId,
    required PatientJoinRequest request,
    required DirectoryRepository directory,
    required PatientsRepository patients,
  }) => showUiSheet<ApproveJoinRequestResult>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    desktopPlacement: UiSheetPlacement.side,
    builder: (_) => ApproveJoinRequestSheet(
      organizationId: organizationId,
      request: request,
      directory: directory,
      patients: patients,
    ),
  );

  @override
  State<ApproveJoinRequestSheet> createState() => _ApproveJoinRequestSheetState();
}

class _ApproveJoinRequestSheetState extends State<ApproveJoinRequestSheet> {
  late final _docNumber = TextEditingController(text: widget.request.documentNumber ?? '');
  late String _docType = (widget.request.documentType?.isNotEmpty ?? false)
      ? widget.request.documentType!
      : 'CURP';
  final _search = TextEditingController();
  final _key = IdempotencyKey.generate();
  Timer? _debounce;

  bool _existing = false;
  PatientSummary? _chosen;
  List<PatientSummary> _results = const [];
  bool _searching = false;
  bool _busy = false;
  String? _error;

  /// El documento que el servidor dijo que ya es de otra ficha, y esa ficha.
  String? _takenDocument;
  PatientSummary? _docOwner;

  @override
  void dispose() {
    _debounce?.cancel();
    _docNumber.dispose();
    _search.dispose();
    super.dispose();
  }

  String get _docKey => '$_docType:${_docNumber.text.trim()}';
  bool get _docTaken => !_existing && _takenDocument != null && _takenDocument == _docKey;

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(text));
  }

  Future<void> _runSearch(String text) async {
    final query = PatientQuery.parse(text);
    if (text.trim().length < 2) {
      setState(() => _results = const []);
      return;
    }
    setState(() => _searching = true);
    final List<PatientSummary> found = switch (query) {
      NameQuery(:final text) => switch (await widget.patients.list(
        widget.organizationId,
        query: text,
        limit: 6,
      )) {
        Success(value: final page) => page.items,
        FailureResult() => const [],
      },
      ExactQuery(:final criteria) => switch (await widget.patients.search(
        widget.organizationId,
        criteria,
      )) {
        Success(value: final list) => list,
        FailureResult() => const [],
      },
      _ => const [],
    };
    if (!mounted || _search.text != text) return;
    setState(() {
      _searching = false;
      _results = found;
    });
  }

  Future<void> _approve() async {
    if (_existing && _chosen == null) return;
    final docError = documentError(_docType, _docNumber.text);
    if (docError != null) {
      setState(() => _error = docError);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final number = _docNumber.text.trim();
    final res = await widget.directory.approveJoinRequest(
      widget.organizationId,
      widget.request.userId,
      input: ApproveJoinRequestInput(
        existingPatientId: _existing ? _chosen?.patientId : null,
        // Con una ficha existente se usa su documento; el campo ni se muestra.
        documentType: _existing || number.isEmpty ? null : _docType,
        documentNumber: _existing ? '' : number,
      ),
      idempotencyKey: _key,
    );
    if (!mounted) return;
    switch (res) {
      case Success(value: final result):
        Navigator.of(context).pop(result);
      case FailureResult(failure: final f):
        final failure = f is PatientsFailure ? f : PatientsFailure(f.message);
        if (failure.code == 'DOCUMENTO_YA_REGISTRADO' && failure.extra['patientId'] is String) {
          final id = failure.extra['patientId'] as String;
          final owner = await widget.patients.record(widget.organizationId, id);
          if (!mounted) return;
          setState(() {
            _busy = false;
            _takenDocument = _docKey;
            _docOwner = switch (owner) {
              Success(value: final r) => PatientSummary(
                patientId: id,
                fullName: r.patient.fullName,
                birthDate: r.patient.birthDate,
                status: r.enrollment.status,
                document: r.patient.document,
              ),
              FailureResult() => null,
            };
          });
          return;
        }
        setState(() {
          _busy = false;
          _error = failure.message;
        });
    }
  }

  void _useExisting(PatientSummary p) => setState(() {
    _existing = true;
    _chosen = p;
    _search.text = p.fullName;
    _results = [p];
  });

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = widget.request;
    final blocked = _docTaken || (_existing && _chosen == null);
    return UiSheet(
      title: 'Aprobar a ${r.fullName}',
      subtitle: 'Podrá agendar y recibir atención en la clínica.',
      actionFlex: const [1, 1],
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Aprobar',
          icon: Icons.check_rounded,
          loading: _busy,
          reason: _docTaken
              ? 'Usa esa ficha o cambia el documento'
              : (_existing && _chosen == null ? 'Elige su ficha' : null),
          onPressed: blocked ? null : _approve,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se aprobó la solicitud',
              body: _error,
            ),
            const SizedBox(height: 16),
          ],
          if (!_existing) ...[
            DocumentFields(
              type: _docType,
              onType: (t) => setState(() => _docType = t),
              controller: _docNumber,
              error: _docTaken ? 'Este documento ya está en otra ficha de la clínica.' : null,
              help:
                  'Es el que escribió en su solicitud. Corrígelo si no coincide con su '
                  'identificación.',
              onChanged: (_) => setState(() {}),
            ),
            if (_docTaken && _docOwner != null) ...[
              const SizedBox(height: 10),
              UiItemList(
                children: [
                  UiListItem(
                    leading: UiAvatar(name: _docOwner!.fullName, size: 36, tone: UiTone.neutral),
                    title: _docOwner!.fullName,
                    detail: bornLabel(_docOwner!.birthDate),
                    footer: [
                      UiButton(
                        label: 'Usar esta ficha',
                        icon: Icons.how_to_reg_outlined,
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: () => _useExisting(_docOwner!),
                      ),
                    ],
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
          ],
          Text('Su ficha', style: ui.text.item.copyWith(fontSize: 15)),
          const SizedBox(height: 4),
          UiRadioRow(
            title: 'Crear una ficha nueva',
            help: 'Con los datos de su solicitud.',
            selected: !_existing,
            onTap: () => setState(() => _existing = false),
          ),
          UiRadioRow(
            title: 'Ya tiene ficha en la clínica',
            help: 'Se usa esa ficha y no se crea otra.',
            selected: _existing,
            divider: true,
            onTap: () => setState(() => _existing = true),
          ),
          if (_existing) ...[
            const SizedBox(height: 8),
            UiField(
              label: 'Buscar su ficha',
              controller: _search,
              hint: 'Nombre o CURP',
              prefixIcon: Icons.search_rounded,
              autofocus: _chosen == null,
              onChanged: (t) {
                setState(() => _chosen = null);
                _onSearch(t);
              },
            ),
            const SizedBox(height: 10),
            if (_searching)
              const SizedBox(height: 56, child: UiShimmer(radius: 18, repeat: true))
            else if (_results.isNotEmpty)
              UiItemList(
                children: [
                  for (final p in _results)
                    UiListItem(
                      leading: UiAvatar(name: p.fullName, size: 32, tone: UiTone.neutral),
                      title: p.fullName,
                      detail: bornLabel(p.birthDate),
                      trailing: _chosen?.patientId == p.patientId
                          ? const UiStatusChip('Elegida', tone: UiTone.brand)
                          : null,
                      onTap: () => setState(() => _chosen = p),
                    ),
                ],
              )
            else if (_search.text.trim().length >= 2)
              Text('No encontramos fichas con «${_search.text.trim()}».', style: ui.text.meta),
          ],
        ],
      ),
    );
  }
}

/// Rechazar una solicitud de alta con su motivo (5 a 500 letras), que la persona leerá.
class RejectJoinRequestSheet extends StatefulWidget {
  const RejectJoinRequestSheet({super.key, required this.request, required this.reject});

  final PatientJoinRequest request;

  /// Devuelve el error o null si se rechazó.
  final Future<String?> Function(String reason) reject;

  static Future<bool?> show(
    BuildContext context, {
    required PatientJoinRequest request,
    required Future<String?> Function(String reason) reject,
  }) => showUiSheet<bool>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    desktopPlacement: UiSheetPlacement.side,
    builder: (_) => RejectJoinRequestSheet(request: request, reject: reject),
  );

  @override
  State<RejectJoinRequestSheet> createState() => _RejectJoinRequestSheetState();
}

class _RejectJoinRequestSheetState extends State<RejectJoinRequestSheet> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  int get _length => _reason.text.trim().length;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.reject(_reason.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _length >= 5 && _length <= 500;
    return UiSheet(
      title: 'Rechazar a ${widget.request.fullName}',
      subtitle: 'Le avisamos y podrá leer el motivo.',
      actionFlex: const [1, 1],
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Rechazar',
          variant: UiButtonVariant.danger,
          loading: _busy,
          reason: ready ? null : (_length > 500 ? 'Acorta el motivo' : 'Escribe el motivo'),
          onPressed: ready ? _submit : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se rechazó la solicitud',
              body: _error,
            ),
            const SizedBox(height: 16),
          ],
          UiField(
            label: 'Motivo',
            controller: _reason,
            required: true,
            lines: 3,
            autofocus: true,
            hint: 'Ej. por ahora no recibimos pacientes nuevos',
            help: 'Entre 5 y 500 letras. Escríbelo para la persona que lo pidió.',
            error: _length > 500 ? 'Usa 500 letras o menos (llevas $_length).' : null,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}
