import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/errors/backend_error_code.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../domain/directory_models.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/directory_repository.dart';
import '../components/patient_dialogs.dart' show documentTypes;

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
String _date(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// «27 nov» (el año sólo si no es el actual).
String _shortDate(DateTime d, DateTime now) =>
    '${d.day} ${_months[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}';

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

enum DirectoryTab { search, mine }

/// Clínicas: directorio público y solicitudes de alta del paciente (propuesta P07–P09,
/// aprobada el 13-dic; HU-008d, AP-140, AP-142, AP-144, AP-146).
///
/// Pestañas de verdad (Buscar · Mis solicitudes); un solo buscador que busca al escribir;
/// cada clínica dice si ya te atiende, si tu solicitud está en revisión o «Solicitar».
/// La solicitud va en una hoja con etiquetas y fecha con selector; «Mis solicitudes»
/// separa lo que sigue en revisión de lo resuelto y dice qué sigue en cada caso.
class OrgDirectoryPage extends StatefulWidget {
  const OrgDirectoryPage({
    super.key,
    this.initialTab = DirectoryTab.search,
    this.now = DateTime.now,
  });

  final DirectoryTab initialTab;
  final DateTime Function() now;

  @override
  State<OrgDirectoryPage> createState() => _OrgDirectoryPageState();
}

class _OrgDirectoryPageState extends State<OrgDirectoryPage> {
  final _repo = serviceLocator<DirectoryRepository>();
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  late DirectoryTab _tab = widget.initialTab;

  // Búsqueda
  String _typed = '';
  String _lastQuery = '';
  bool _searching = false;
  bool _loadingMoreOrgs = false;
  String? _searchError;
  List<DirectoryOrganization> _orgs = const [];
  String? _orgsNextToken;

  // Mis solicitudes
  bool _loadingMine = true;
  bool _loadingMoreMine = false;
  String? _mineError;
  List<PatientJoinRequest> _myRequests = const [];
  String? _mineNextToken;
  String? _cancellingOrgId;

  @override
  void initState() {
    super.initState();
    _loadMyRequests();
  }

  @override
  void didUpdateWidget(OrgDirectoryPage old) {
    super.didUpdateWidget(old);
    // Llegar a `/directorio?tab=mis` estando ya en el directorio cambia de pestaña.
    if (old.initialTab != widget.initialTab) {
      _tab = widget.initialTab;
      if (_tab == DirectoryTab.mine) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadMyRequests();
        });
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    setState(() => _typed = trimmed);
    if (trimmed.length < 2) {
      setState(() {
        _lastQuery = '';
        _orgs = const [];
        _orgsNextToken = null;
        _searchError = null;
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(trimmed));
  }

  Future<void> _search(String query, {bool append = false}) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return;
    setState(() {
      if (append) {
        _loadingMoreOrgs = true;
      } else {
        _searching = true;
        _searchError = null;
        _lastQuery = trimmed;
      }
    });
    final result = await _repo.searchDirectory(trimmed, nextToken: append ? _orgsNextToken : null);
    if (!mounted || (!append && trimmed != _lastQuery)) return;
    setState(() {
      _searching = false;
      _loadingMoreOrgs = false;
      switch (result) {
        case Success(value: final page):
          _orgs = append ? [..._orgs, ...page.items] : page.items;
          _orgsNextToken = page.nextToken;
          _searchError = null;
        case FailureResult(failure: final f):
          _searchError = f.message;
      }
    });
  }

  Future<void> _loadMyRequests({bool append = false}) async {
    setState(() {
      if (append) {
        _loadingMoreMine = true;
      } else {
        _loadingMine = true;
        _mineError = null;
      }
    });
    final result = await _repo.listMyJoinRequests(nextToken: append ? _mineNextToken : null);
    if (!mounted) return;
    setState(() {
      _loadingMine = false;
      _loadingMoreMine = false;
      switch (result) {
        case Success(value: final page):
          _myRequests = append ? [..._myRequests, ...page.items] : page.items;
          _mineNextToken = page.nextToken;
          _mineError = null;
        case FailureResult(failure: final f):
          _mineError = f.message;
      }
    });
  }

  Future<void> _request(DirectoryOrganization org) async {
    final auth = context.read<AuthCubit>().state;
    final profile = auth is Authenticated ? auth.profile : null;
    final created = await showUiSheet<PatientJoinRequest>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      useRootNavigator: true,
      builder: (_) => JoinRequestSheet(
        organization: org,
        fullName: profile?.fullName ?? '',
        phone: profile?.phoneNumber ?? '',
        email: profile?.email ?? '',
        repository: _repo,
        now: widget.now,
      ),
    );
    if (created == null || !mounted) return;
    showUiToast(
      context,
      'Solicitud enviada a ${org.displayName}',
      icon: Icons.send_rounded,
      tone: UiTone.success,
    );
    setState(() => _tab = DirectoryTab.mine);
    await _loadMyRequests();
  }

  Future<void> _cancel(PatientJoinRequest req) async {
    final ok = await showUiConfirm(
      context,
      title: '¿Cancelar tu solicitud?',
      body: '${req.displayOrganizationName} ya no la verá. Puedes enviar otra cuando quieras.',
      confirmLabel: 'Cancelar solicitud',
      cancelLabel: 'Mantener solicitud',
      danger: true,
      icon: Icons.close_rounded,
    );
    if (!ok || !mounted) return;
    setState(() => _cancellingOrgId = req.organizationId);
    final res = await _repo.cancelMyJoinRequest(req.organizationId);
    if (!mounted) return;
    setState(() => _cancellingOrgId = null);
    switch (res) {
      case Success():
        showUiToast(context, 'Solicitud cancelada', icon: Icons.check_rounded);
      case FailureResult(failure: final f):
        final code = f is PatientsFailure ? f.code : null;
        showUiToast(
          context,
          code == BackendErrorCode.requestAlreadyResolved
              ? 'La clínica ya respondió tu solicitud'
              : 'No pudimos cancelar tu solicitud',
          subtitle: code == BackendErrorCode.requestAlreadyResolved ? null : f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
    await _loadMyRequests();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          _loadMyRequests(),
          if (_tab == DirectoryTab.search && _lastQuery.isNotEmpty) _search(_lastQuery),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          UiScreenHeader(
            title: 'Clínicas',
            subtitle: 'Busca dónde te atiendes y pide que te den de alta.',
            titleSize: wide ? 28 : 24,
          ),
          UiTabs<DirectoryTab>(
            tabs: [
              const UiTabItem(id: DirectoryTab.search, label: 'Buscar'),
              UiTabItem(
                id: DirectoryTab.mine,
                label: 'Mis solicitudes',
                count: _myRequests.isEmpty ? null : _myRequests.length,
              ),
            ],
            active: _tab,
            onChanged: (t) {
              setState(() => _tab = t);
              if (t == DirectoryTab.mine) _loadMyRequests();
            },
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 18, pad, 0),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 760 : double.infinity),
                child: _tab == DirectoryTab.search ? _searchTab() : _mineTab(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /* ───────────── Buscar ───────────── */

  Widget _searchTab() {
    final text = context.ui.text;
    final pending = {for (final r in _myRequests.where((r) => r.isPending)) r.organizationId};
    final approved = {for (final r in _myRequests.where((r) => r.isApproved)) r.organizationId};

    final Widget body;
    if (_typed.isEmpty) {
      body = const UiEmptyState(
        icon: Icons.apartment_rounded,
        title: 'Busca por nombre o ciudad',
        body: 'Aparecen las clínicas y consultorios que reciben pacientes por MediOps.',
      );
    } else if (_typed.length < 2) {
      body = Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Text('Escribe al menos 2 letras.', style: text.meta),
      );
    } else if (_searching) {
      body = const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_searchError != null) {
      body = UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos buscar',
        body: _searchError,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: () => _search(_lastQuery),
        ),
      );
    } else if (_orgs.isEmpty) {
      body = UiEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No encontramos «$_lastQuery»',
        body:
            'Revisa cómo se escribe o busca por ciudad. Si tu clínica no aparece, aún no '
            'recibe pacientes por MediOps.',
      );
    } else {
      final n = _orgs.length;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '$n${_orgsNextToken != null ? '+' : ''} ${n == 1 ? 'resultado' : 'resultados'}',
              style: text.meta,
            ),
          ),
          UiItemList(
            children: [
              for (final org in _orgs)
                _OrganizationRow(
                  organization: org,
                  approved: approved.contains(org.organizationId),
                  pending: pending.contains(org.organizationId),
                  onRequest: () => _request(org),
                ),
            ],
          ),
          if (_orgsNextToken != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: UiButton(
                  label: 'Ver más',
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  loading: _loadingMoreOrgs,
                  onPressed: _loadingMoreOrgs ? null : () => _search(_lastQuery, append: true),
                ),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiSearchField(
          controller: _searchCtrl,
          hint: 'Nombre de la clínica o ciudad',
          clearLabel: 'Borrar búsqueda',
          onChanged: _onSearchChanged,
          onSubmitted: (v) {
            _debounce?.cancel();
            _search(v);
          },
        ),
        const SizedBox(height: 16),
        body,
      ],
    );
  }

  /* ───────────── Mis solicitudes ───────────── */

  Widget _mineTab() {
    if (_loadingMine && _myRequests.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_mineError != null && _myRequests.isEmpty) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar tus solicitudes',
        body: _mineError,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: _loadMyRequests,
        ),
      );
    }
    if (_myRequests.isEmpty) {
      return UiEmptyState(
        icon: Icons.send_rounded,
        title: 'Aún no envías solicitudes',
        body: 'Busca tu clínica y pide que te den de alta como paciente.',
        action: UiButton(
          label: 'Buscar clínica',
          icon: Icons.search_rounded,
          variant: UiButtonVariant.soft,
          size: UiButtonSize.sm,
          onPressed: () => setState(() => _tab = DirectoryTab.search),
        ),
      );
    }

    final now = widget.now();
    final pending = _myRequests.where((r) => r.isPending).toList();
    final resolved = _myRequests.where((r) => !r.isPending).toList();
    Widget list(List<PatientJoinRequest> items) => UiItemList(
      children: [
        for (final r in items)
          _RequestRow(
            request: r,
            now: now,
            cancelling: _cancellingOrgId == r.organizationId,
            onCancel: () => _cancel(r),
            onSearch: () => setState(() => _tab = DirectoryTab.search),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pending.isNotEmpty) UiSection(title: 'En revisión', bare: true, child: list(pending)),
        if (pending.isNotEmpty && resolved.isNotEmpty) const SizedBox(height: 24),
        if (resolved.isNotEmpty) UiSection(title: 'Resueltas', bare: true, child: list(resolved)),
        if (_mineNextToken != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: UiButton(
                label: 'Ver más',
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                loading: _loadingMoreMine,
                onPressed: _loadingMoreMine ? null : () => _loadMyRequests(append: true),
              ),
            ),
          ),
      ],
    );
  }
}

class _OrganizationRow extends StatelessWidget {
  const _OrganizationRow({
    required this.organization,
    required this.approved,
    required this.pending,
    required this.onRequest,
  });

  final DirectoryOrganization organization;
  final bool approved;
  final bool pending;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final org = organization;
    final known = approved || pending;
    final ui = context.ui;
    final type = org.type == 'SOLO_PRACTICE';
    final detail = [
      organizationTypeLabel(org.type),
      if (org.city != null && org.city!.isNotEmpty) org.city!,
    ].join(' · ');
    // Fila propia (no UiListItem): el botón va centrado a la derecha y no empuja el detalle.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          UiIconBox(
            icon: type ? Icons.medical_services_outlined : Icons.apartment_rounded,
            tone: known ? UiTone.brand : UiTone.neutral,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(org.displayName, style: ui.text.item),
                const SizedBox(height: 2),
                Text(detail, style: ui.text.support),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (approved)
            const UiStatusChip('Te atiende', tone: UiTone.success, dot: true)
          else if (pending)
            const UiStatusChip('En revisión', tone: UiTone.warning, dot: true)
          else
            UiButton(
              label: 'Solicitar',
              variant: UiButtonVariant.soft,
              size: UiButtonSize.sm,
              onPressed: onRequest,
            ),
        ],
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.request,
    required this.now,
    required this.cancelling,
    required this.onCancel,
    required this.onSearch,
  });

  final PatientJoinRequest request;
  final DateTime now;
  final bool cancelling;
  final VoidCallback onCancel;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = request;
    String? when(DateTime? d) => d == null ? null : _shortDate(d.toLocal(), now);
    final sent = when(r.createdAt);
    final answered = when(r.resolvedAt ?? r.updatedAt);

    final (IconData icon, UiTone tone, String detail) = switch (r.status) {
      JoinRequestStatus.pending => (
        Icons.hourglass_top_rounded,
        UiTone.warning,
        sent == null ? 'Aún sin respuesta' : 'Enviada el $sent · aún sin respuesta',
      ),
      JoinRequestStatus.approved => (
        Icons.check_circle_outline_rounded,
        UiTone.success,
        answered == null ? 'Aprobada' : 'Aprobada el $answered',
      ),
      JoinRequestStatus.rejected => (
        Icons.cancel_outlined,
        UiTone.error,
        answered == null ? 'Rechazada' : 'Respondida el $answered',
      ),
      _ => (
        Icons.block_rounded,
        UiTone.neutral,
        answered == null ? 'Cancelada' : 'Cancelada el $answered',
      ),
    };

    final birth = DateTime.tryParse(r.birthDate);
    Widget datum(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 92, child: Text(label, style: ui.text.meta)),
          Expanded(
            child: Text(value, style: ui.text.support.copyWith(color: ui.colors.text)),
          ),
        ],
      ),
    );

    final Widget? body = switch (r.status) {
      JoinRequestStatus.pending => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            datum('Nombre', r.fullName),
            datum('Nacimiento', birth == null ? r.birthDate : _date(birth)),
          ],
        ),
      ),
      JoinRequestStatus.approved => const Padding(
        padding: EdgeInsets.only(top: 8),
        child: UiNotice(
          tone: UiTone.success,
          title: 'Ya eres paciente',
          body:
              'Para ver tu expediente aquí, pide en recepción que vinculen tu cuenta. Lleva '
              'tu identificación.',
        ),
      ),
      JoinRequestStatus.rejected when (r.resolutionReason ?? '').isNotEmpty => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text.rich(
          TextSpan(
            children: [
              const TextSpan(
                text: 'Motivo: ',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              TextSpan(text: r.resolutionReason),
            ],
          ),
          style: ui.text.body.copyWith(fontSize: 13.5),
        ),
      ),
      _ => null,
    };

    return UiListItem(
      leading: UiIconBox(icon: icon, tone: tone),
      title: r.displayOrganizationName,
      detail: detail,
      trailing: r.isPending
          ? null
          : UiStatusChip(joinRequestStatusLabel(r.status), tone: tone, dot: true),
      body: body,
      footer: [
        if (r.isPending)
          UiButton(
            label: 'Cancelar solicitud',
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            loading: cancelling,
            onPressed: cancelling ? null : onCancel,
          ),
        if (r.isRejected)
          UiButton(
            label: 'Buscar otra clínica',
            icon: Icons.search_rounded,
            variant: UiButtonVariant.soft,
            size: UiButtonSize.sm,
            onPressed: onSearch,
          ),
      ],
    );
  }
}

/* ───────────── Solicitar alta ───────────── */

/// Hoja «Solicitar alta» (P08): etiquetas arriba, «(opcional)» en la etiqueta, fecha con
/// selector e identificación con su tipo. Devuelve la solicitud creada.
class JoinRequestSheet extends StatefulWidget {
  const JoinRequestSheet({
    super.key,
    required this.organization,
    required this.repository,
    this.fullName = '',
    this.phone = '',
    this.email = '',
    this.now = DateTime.now,
  });

  final DirectoryOrganization organization;
  final DirectoryRepository repository;
  final String fullName;
  final String phone;
  final String email;
  final DateTime Function() now;

  @override
  State<JoinRequestSheet> createState() => _JoinRequestSheetState();
}

class _JoinRequestSheetState extends State<JoinRequestSheet> {
  late final _name = TextEditingController(text: widget.fullName);
  late final _phone = TextEditingController(text: widget.phone);
  late final _email = TextEditingController(text: widget.email);
  final _docNumber = TextEditingController();
  final _reason = TextEditingController();
  final _key = IdempotencyKey.generate();
  DateTime? _birth;
  String _docType = 'CURP';
  bool _tried = false;
  bool _sending = false;
  String? _serverError;
  bool _alreadyEnrolled = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _docNumber, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _nameError =>
      _tried && _name.text.trim().length < 3 ? 'Escribe tu nombre completo.' : null;
  String? get _birthError => _tried && _birth == null ? 'Elige tu fecha de nacimiento.' : null;

  Future<void> _pickBirth() async {
    final now = widget.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 30, 1, 1),
      firstDate: DateTime(1900),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Fecha de nacimiento',
    );
    if (picked != null) setState(() => _birth = picked);
  }

  Future<void> _pickDocType() async {
    final picked = await showUiSheet<String>(
      context: context,
      builder: (sheetContext) => UiSheet(
        title: 'Identificación',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in documentTypes.entries)
              UiListItem(
                title: e.value,
                trailing: e.key == _docType
                    ? Icon(Icons.check_rounded, size: 20, color: context.ui.colors.primary)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(e.key),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _docType = picked);
  }

  Future<void> _submit() async {
    setState(() => _tried = true);
    if (_nameError != null || _birthError != null) return;
    setState(() {
      _sending = true;
      _serverError = null;
      _alreadyEnrolled = false;
    });
    final number = _docNumber.text.trim();
    final res = await widget.repository.submitJoinRequest(
      CreateJoinRequestInput(
        organizationId: widget.organization.organizationId,
        fullName: _name.text.trim(),
        birthDate: _iso(_birth!),
        phone: _phone.text,
        email: _email.text,
        documentType: number.isEmpty ? null : _docType,
        documentNumber: number,
        reason: _reason.text,
      ),
      idempotencyKey: _key,
    );
    if (!mounted) return;
    switch (res) {
      case Success(value: final req):
        Navigator.of(context).pop(req);
      case FailureResult(failure: final f):
        final code = f is PatientsFailure ? f.code : null;
        setState(() {
          _sending = false;
          _alreadyEnrolled = code == BackendErrorCode.patientAlreadyEnrolled;
          _serverError = f.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final org = widget.organization;
    final city = org.city ?? '';
    const gap = SizedBox(height: 16);
    return UiSheet(
      title: 'Solicitar alta',
      subtitle: [org.displayName, if (city.isNotEmpty) city].join(' · '),
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Enviar solicitud',
          icon: Icons.send_rounded,
          expand: true,
          loading: _sending,
          onPressed: _sending ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.info_outline_rounded, size: 17, color: ui.colors.textTertiary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'La clínica revisa tus datos y crea tu expediente. Te avisamos por correo '
                  'cuando responda.',
                  style: ui.text.support.copyWith(fontSize: 13),
                ),
              ),
            ],
          ),
          if (_serverError != null) ...[
            gap,
            UiNotice(
              tone: UiTone.error,
              icon: Icons.warning_amber_rounded,
              title: _alreadyEnrolled
                  ? 'Ya eres paciente de esta clínica'
                  : 'No pudimos enviar tu solicitud',
              body: _alreadyEnrolled
                  ? 'Tu expediente ya está ahí. Si no lo ves en tu cuenta, pide en recepción que '
                        'la vinculen.'
                  : _serverError,
            ),
          ],
          gap,
          UiField(
            label: 'Nombre completo',
            controller: _name,
            help: 'Como aparece en tu identificación.',
            error: _nameError,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            onChanged: (_) => setState(() {}),
          ),
          gap,
          UiSelectField(
            label: 'Fecha de nacimiento',
            value: _birth == null ? null : _date(_birth!),
            placeholder: 'Elige la fecha',
            icon: Icons.calendar_today_outlined,
            error: _birthError,
            onTap: _pickBirth,
          ),
          gap,
          UiField(
            label: 'Teléfono (opcional)',
            controller: _phone,
            hint: '10 dígitos',
            unit: '+52',
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 +()-]'))],
          ),
          gap,
          UiField(
            label: 'Correo (opcional)',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 150,
                child: UiSelectField(
                  label: 'Identificación',
                  value: documentTypes[_docType] ?? _docType,
                  onTap: _pickDocType,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: UiField(
                  label: 'Número (opcional)',
                  controller: _docNumber,
                  hint: _docType == 'CURP' ? '18 caracteres' : null,
                  inputFormatters: [UpperCaseTextFormatter()],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Ayuda a la clínica a encontrar tu expediente si ya tienes uno.',
              style: ui.text.meta,
            ),
          ),
          gap,
          UiField(
            label: 'Motivo (opcional)',
            controller: _reason,
            hint: 'Ej. Quiero agendar una consulta de control',
            lines: 2,
          ),
        ],
      ),
    );
  }
}

/// El número de identificación se escribe en mayúsculas (CURP, RFC, INE).
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}
